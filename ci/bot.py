"""Answers in place of the mautrix bridges' bots, with the exact texts they use."""
import html
import threading
import time
import traceback
import urllib.parse

from server import bridge_info, call, chat, login, mxid, send

PEOPLE = {"whatsapp_12025550143": "June Park", "messenger_11": "June Park", "messenger_12": "June Palmer"}


def link(target, text):
    return f'<a href="https://matrix.to/#/{urllib.parse.quote(target, safe="@:")}">{html.escape(text)}</a>'


def person(user):
    identifier = user.split("_")[1]
    return f"`{identifier}` / {PEOPLE[user]}", f"<code>{identifier}</code> / {link(mxid(user), PEOPLE[user])}"


def answer(bot, command, argument):
    """The reply as text and HTML, or None for messages that aren't commands."""
    network = bot.removesuffix("bot")
    if command == "resolve-identifier":
        user = f"{network}_{argument.lstrip('+')}"
        if user not in PEOPLE:
            return f"Failed to resolve identifier: the server said {argument} is not on WhatsApp", None
        text, formatted = person(user)
        return f"Found {text}", f"Found {formatted}"
    if command == "search":
        found = [person(u) for u, name in PEOPLE.items() if u.startswith(network) and argument.lower() in name.lower()]
        if not found:
            return "Search results:", None
        return ("Search results:\n\n" + "\n".join(f"* {text}" for text, _ in found),
                "<p>Search results:</p>\n<ul>\n" + "\n".join(f"<li>{formatted}</li>" for _, formatted in found) + "\n</ul>")
    if command == "start-chat":
        user = argument.lstrip("@").split(":")[0]
        room_id = chat({bot: login(bot), "demo": login("demo"), user: login(user)}, bot, [user], [])
        text, formatted = person(user)
        return f"Created chat with {text}: {PEOPLE[user]}", f"Created chat with {formatted}: {link(room_id, PEOPLE[user])}"
    return None


def handle(bot, token, room_id, event):
    if event["sender"] != mxid("demo"):
        return
    if event["type"] == "com.beeper.accept_message_request":
        info = bridge_info(bot)
        path = f"/rooms/{urllib.parse.quote(room_id)}/state/m.bridge/{urllib.parse.quote(info['state_key'], safe='')}"
        call("PUT", path, token, info["content"])
    elif event["type"] == "m.room.message":
        command, _, argument = event["content"].get("body", "").partition(" ")
        reply = answer(bot, command, argument)
        if reply:
            text, formatted = reply
            extra = {"format": "org.matrix.custom.html", "formatted_body": formatted} if formatted else {}
            send(token, room_id, {"msgtype": "m.notice", "body": text, **extra})


def run(bot):
    token = login(bot)
    since = call("GET", "/sync?timeout=0", token)["next_batch"]
    print(f"{bot} is listening", flush=True)
    while True:
        try:
            update = call("GET", f"/sync?timeout=30000&since={since}", token)
            since = update["next_batch"]
            for room_id, room in update.get("rooms", {}).get("join", {}).items():
                for event in room["timeline"]["events"]:
                    handle(bot, token, room_id, event)
        except Exception:
            traceback.print_exc()
            time.sleep(1)


for name in ("whatsappbot", "messengerbot"):
    threading.Thread(target=run, args=(name,)).start()
