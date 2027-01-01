"""Talks to the throwaway CI server, as its users and as the bridges that mirror other networks."""
import hashlib
import hmac
import json
import pathlib
import re
import struct
import time
import urllib.parse
import urllib.request
import zlib

BASE = "http://localhost:8008/_matrix/client/v3"


def call(method, path, token=None, body=None):
    request = urllib.request.Request(
        BASE + path, method=method, data=json.dumps(body or {}).encode(),
        headers={"Content-Type": "application/json", **({"Authorization": f"Bearer {token}"} if token else {})})
    with urllib.request.urlopen(request) as response:
        return json.load(response)


def register(user):
    """Uses the secret in the server's own settings, which the start script leaves in this folder."""
    secret = re.search(r'^registration_shared_secret: "?([^"\n]+)', pathlib.Path("homeserver.yaml").read_text(), re.M)[1]
    admin = "http://localhost:8008/_synapse/admin/v1/register"
    with urllib.request.urlopen(admin) as response:
        nonce = json.load(response)["nonce"]
    fields = [nonce, user, f"{user}-password", "notadmin"]
    body = {"nonce": nonce, "username": user, "password": f"{user}-password", "admin": False,
            "mac": hmac.new(secret.encode(), "\0".join(fields).encode(), hashlib.sha1).hexdigest()}
    request = urllib.request.Request(admin, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    urllib.request.urlopen(request).close()


def login(user):
    return call("POST", "/login", body={
        "type": "m.login.password", "password": f"{user}-password",
        "identifier": {"type": "m.id.user", "user": user}})["access_token"]


def mxid(user):
    return f"@{user}:localhost"


def picture(top, bottom, width=480, height=480):
    """A plain vertical gradient, as PNG bytes."""
    rows = bytearray()
    for y in range(height):
        pixel = bytes(int(a + (b - a) * y / height) for a, b in zip(top, bottom))
        rows += b"\0" + pixel * width
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes(rows))) + chunk(b"IEND", b""))


def upload(token, data, mimetype="image/png"):
    request = urllib.request.Request("http://localhost:8008/_matrix/media/v3/upload", method="POST",
                                     data=data, headers={"Content-Type": mimetype, "Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(request) as response:
        return json.load(response)["content_uri"]


# What the bridges announce about each chat (shortened).
FEATURES = {"reply": 2, "reaction": 2, "reaction_count": 1, "edit": 2, "edit_max_age": 900,
            "delete": 2, "delete_max_age": 172800, "max_text_length": 1000,
            "file": {"m.image": {"mime_types": {"image/jpeg": 2, "image/png": 2}, "caption": 2, "max_size": 16777216},
                     "m.video": {"mime_types": {"video/mp4": 2}, "caption": 2, "max_size": 16777216},
                     "m.file": {"mime_types": {"*/*": 2}, "caption": 2, "max_size": 1000000},
                     "org.matrix.msc3245.voice": {"mime_types": {"audio/ogg; codecs=opus": 2}, "caption": -1}},
            "message_request": {"accept_with_button": 2}}


def bridge_info(bot, is_request=False):
    """What a bridge writes into each room it creates, filed under its own name."""
    channel = {"id": "chat", **({"com.beeper.message_request": True} if is_request else {})}
    return {"type": "m.bridge", "state_key": f"localhost/{bot.removesuffix('bot')}",
            "content": {"bridgebot": mxid(bot), "channel": channel}}


def chat(tokens, owner, members, messages, name=None, is_portal=True, is_request=False):
    """`owner` creates the chat (the bridge bot, or a person), everyone joins, then messages are sent."""
    everyone = [*members, "demo"]
    body = {"preset": "private_chat", "invite": [mxid(u) for u in everyone], "is_direct": name is None}
    if name:
        body["name"] = name
    if owner.endswith("bot") and is_portal:
        info = bridge_info(owner, is_request)
        body["initial_state"] = [info, {"type": "com.beeper.room_features", "state_key": info["state_key"], "content": FEATURES},
                                 {"type": "io.element.functional_members", "state_key": "",
                                  "content": {"service_members": [mxid(owner)]}}]
    room_id = call("POST", "/createRoom", tokens[owner], body)["room_id"]
    for user in everyone:
        call("POST", f"/join/{urllib.parse.quote(room_id)}", tokens[user])
    for content in messages:
        send(tokens[content[0]], room_id, content[1])
    return room_id


def send(token, room_id, content):
    if isinstance(content, str):
        content = {"msgtype": "m.text", "body": content}
    call("PUT", f"/rooms/{urllib.parse.quote(room_id)}/send/m.room.message/{time.time_ns()}", token, content)
