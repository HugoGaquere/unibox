"""Fills the throwaway CI server with chats shaped like the ones mautrix bridges create."""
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
                     "org.matrix.msc3245.voice": {"mime_types": {"audio/ogg; codecs=opus": 2}, "caption": -1}}}


def chat(owner, members, messages, name=None, is_portal=True):
    """`owner` creates the chat (the bridge bot, or a person), everyone joins, then messages are sent."""
    everyone = [*members, "demo"]
    body = {"preset": "private_chat", "invite": [mxid(u) for u in everyone], "is_direct": name is None}
    if name:
        body["name"] = name
    if owner.endswith("bot") and is_portal:
        body["initial_state"] = [{"type": "io.element.functional_members", "state_key": "",
                                  "content": {"service_members": [mxid(owner)]}},
                                 # Bridges file what they know about a chat under their own name.
                                 {"type": "com.beeper.room_features", "state_key": f"localhost/{owner.removesuffix('bot')}",
                                  "content": FEATURES}]
    room = urllib.parse.quote(call("POST", "/createRoom", tokens[owner], body)["room_id"])
    for user in everyone:
        call("POST", f"/join/{room}", tokens[user])
    for index, (sender, content) in enumerate(messages):
        if isinstance(content, str):
            content = {"msgtype": "m.text", "body": content}
        call("PUT", f"/rooms/{room}/send/m.room.message/{time.time_ns()}-{index}", tokens[sender], content)


names = {"demo": "Demo", "sam": "Sam", "whatsapp_1": "Alice Martin", "whatsapp_2": "Lea Petit",
         "whatsapp_3": "Tom Weber", "instagram_1": "Studio Nord",
         "messenger_1": "Chloe", "messenger_2": "Marc", "whatsappbot": "WhatsApp bridge bot",
         "instagrambot": "Instagram bridge bot", "messengerbot": "Messenger bridge bot"}
colours = {"whatsapp_1": ((255, 170, 120), (200, 70, 90)), "instagram_1": ((120, 190, 255), (60, 80, 190)),
           "messenger_1": ((150, 220, 170), (40, 130, 110)), "messenger_2": ((250, 210, 120), (210, 130, 50))}
for user in names:
    register(user)
tokens = {user: login(user) for user in names}
for user, name in names.items():
    profile = f"/profile/{urllib.parse.quote(mxid(user))}"
    call("PUT", f"{profile}/displayname", tokens[user], {"displayname": name})
    if user in colours:
        call("PUT", f"{profile}/avatar_url", tokens[user], {"avatar_url": upload(tokens[user], picture(*colours[user]))})

photo = {"msgtype": "m.image", "body": "lake.png",
         "url": upload(tokens["whatsapp_1"], picture((120, 180, 240), (20, 90, 80), 800, 600)),
         "info": {"w": 800, "h": 600, "mimetype": "image/png"}}

media = pathlib.Path(__file__).parent.parent / "Tests/Media"
studio = tokens["instagram_1"]
video = {"msgtype": "m.video", "body": "video.mp4", "url": upload(studio, (media / "video.mp4").read_bytes(), "video/mp4"),
         "info": {"w": 640, "h": 360, "duration": 3000, "mimetype": "video/mp4",
                  "thumbnail_url": upload(studio, picture((120, 180, 240), (20, 90, 80), 640, 360))}}
voice = {"msgtype": "m.audio", "body": "voice.ogg", "url": upload(studio, (media / "voice.ogg").read_bytes(), "audio/ogg"),
         "info": {"duration": 4000, "mimetype": "audio/ogg; codecs=opus"}, "org.matrix.msc3245.voice": {},
         "org.matrix.msc1767.audio": {"duration": 4000, "waveform": [abs(n * 37 % 200 - 100) * 10 for n in range(60)]}}
document = b"Opening hours: 9 to 18\n"
text_file = {"msgtype": "m.file", "body": "opening-hours.txt", "url": upload(studio, document, "text/plain"),
             "info": {"size": len(document), "mimetype": "text/plain"}}

# Only the bot and the user: this is where a bridge is managed, not a conversation.
chat("whatsappbot", [], [("whatsappbot", "You're logged in")], is_portal=False)
chat("whatsappbot", ["whatsapp_3"], [("whatsapp_3", f"Message number {n}") for n in range(1, 121)])
chat("sam", [], [("sam", "The new server is up")])
chat("whatsappbot", ["whatsapp_2"], [("whatsapp_2", "Are you there?")])
chat("messengerbot", ["messenger_1", "messenger_2"],
     [("messenger_1", "Who's driving on Saturday?"), ("messenger_2", "Not me, my car is in the garage"),
      ("messenger_2", "But I can bring lunch"), ("demo", "I can")], name="Weekend hike")
chat("instagrambot", ["instagram_1"],
     [("instagram_1", video), ("instagram_1", voice), ("instagram_1", text_file), ("instagram_1", "Thanks for the photos")])
chat("whatsappbot", ["whatsapp_1"],
     [("whatsapp_1", "Still up for a hike on Sunday?"), ("demo", "Absolutely. Where to?"), ("whatsapp_1", photo),
      ("whatsapp_1", "Found this lake near the trail."), ("demo", "Wow. Can we get there by train?"),
      ("whatsapp_1", "Yes, there's one at eight: https://example.org/trains"), ("whatsapp_1", "See you at eight!")])
# Instagram is signed out, as its bridge reports it: the last thing that happened there.
chat("instagrambot", [], [("instagrambot", "State update for demo: `BAD_CREDENTIALS` (`ig-logged-out`): Signed out")], is_portal=False)
print("Seeded 8 chats")
