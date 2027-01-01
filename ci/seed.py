"""Fills the throwaway CI server with chats shaped like the ones mautrix bridges create."""
import json
import time
import urllib.parse
import urllib.request

BASE = "http://localhost:8008/_matrix/client/v3"


def call(method, path, token=None, body=None):
    request = urllib.request.Request(
        BASE + path, method=method, data=json.dumps(body or {}).encode(),
        headers={"Content-Type": "application/json", **({"Authorization": f"Bearer {token}"} if token else {})})
    with urllib.request.urlopen(request) as response:
        return json.load(response)


def login(user):
    return call("POST", "/login", body={
        "type": "m.login.password", "password": f"{user}-password",
        "identifier": {"type": "m.id.user", "user": user}})["access_token"]


def mxid(user):
    return f"@{user}:localhost"


def chat(owner, members, messages, name=None):
    """`owner` creates the chat (the bridge bot, or a person), everyone joins, then messages are sent."""
    everyone = [*members, "demo"]
    body = {"preset": "private_chat", "invite": [mxid(u) for u in everyone], "is_direct": name is None}
    if name:
        body["name"] = name
    if owner.endswith("bot"):
        body["initial_state"] = [{"type": "io.element.functional_members", "state_key": "",
                                  "content": {"service_members": [mxid(owner)]}}]
    room = urllib.parse.quote(call("POST", "/createRoom", tokens[owner], body)["room_id"])
    for user in everyone:
        call("POST", f"/join/{room}", tokens[user])
    for index, (sender, text) in enumerate(messages):
        call("PUT", f"/rooms/{room}/send/m.room.message/{time.time_ns()}-{index}", tokens[sender],
             {"msgtype": "m.text", "body": text})


names = {"demo": "Demo", "sam": "Sam", "whatsapp_1": "Alice Martin", "instagram_1": "Studio Nord",
         "messenger_1": "Chloe", "messenger_2": "Marc", "whatsappbot": "WhatsApp bridge bot",
         "instagrambot": "Instagram bridge bot", "messengerbot": "Messenger bridge bot"}
tokens = {user: login(user) for user in names}
for user, name in names.items():
    call("PUT", f"/profile/{urllib.parse.quote(mxid(user))}/displayname", tokens[user], {"displayname": name})

chat("sam", [], [("sam", "The new server is up")])
chat("messengerbot", ["messenger_1", "messenger_2"],
     [("messenger_1", "Who's driving on Saturday?"), ("demo", "I can")], name="Weekend hike")
chat("instagrambot", ["instagram_1"], [("instagram_1", "Thanks for the photos")])
chat("whatsappbot", ["whatsapp_1"], [("whatsapp_1", "Table's booked"), ("whatsapp_1", "See you at eight!")])
print("Seeded 4 chats")
