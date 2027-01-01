"""Fills the throwaway CI server with chats shaped like the ones mautrix bridges create."""
import pathlib
import urllib.parse

from server import call, chat, login, mxid, picture, register, upload

names = {"demo": "Demo", "sam": "Sam", "whatsapp_1": "Alice Martin", "whatsapp_2": "Lea Petit",
         "whatsapp_3": "Tom Weber", "instagram_1": "Studio Nord",
         "messenger_1": "Chloe", "messenger_2": "Marc", "messenger_3": "Alex Reed",
         "messenger_4": "Lee Ng",
         # People the bridges can find, without a chat yet.
         "whatsapp_12025550143": "June Park", "messenger_11": "June Park", "messenger_12": "June Palmer",
         "whatsappbot": "WhatsApp bridge bot",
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

reel = {"msgtype": "m.notice", "body": "Unsupported message. Use the Instagram app to view."}
named = {"msgtype": "m.text", "body": "@Demo can you drive?", "format": "org.matrix.custom.html",
         "formatted_body": f'<a href="https://matrix.to/#/{mxid("demo")}">@Demo</a> can you drive?',
         "m.mentions": {"user_ids": [mxid("demo")]}}

# Only the bot and the user: this is where a bridge is managed, not a conversation.
chat(tokens, "whatsappbot", [], [("whatsappbot", "You're logged in")], is_portal=False)
chat(tokens, "messengerbot", [], [("messengerbot", "You're logged in")], is_portal=False)
chat(tokens, "whatsappbot", ["whatsapp_3"], [("whatsapp_3", f"Message number {n}") for n in range(1, 121)])
chat(tokens, "sam", [], [("sam", "The new server is up")])
chat(tokens, "whatsappbot", ["whatsapp_2"], [("whatsapp_2", "Are you there?")])
chat(tokens, "messengerbot", ["messenger_1", "messenger_2"],
     [("messenger_1", "Who's driving on Saturday?"), ("messenger_2", "Not me, my car is in the garage"),
      ("messenger_2", "But I can bring lunch"), ("messenger_1", named), ("demo", "I can")], name="Weekend hike")
# People who aren't contacts, so the network holds their chats back until they are accepted.
chat(tokens, "messengerbot", ["messenger_4"], [("messenger_4", "Is the bike still for sale?")], is_request=True)
chat(tokens, "messengerbot", ["messenger_3"], [("messenger_3", "Hi, did you leave a hat at the studio?")], is_request=True)
chat(tokens, "instagrambot", ["instagram_1"],
     [("instagram_1", reel), ("instagram_1", video), ("instagram_1", voice), ("instagram_1", text_file), ("instagram_1", "Thanks for the photos")])
chat(tokens, "whatsappbot", ["whatsapp_1"],
     [("whatsapp_1", "Still up for a hike on Sunday?"), ("demo", "Absolutely. Where to?"), ("whatsapp_1", photo),
      ("whatsapp_1", "Found this lake near the trail."), ("demo", "Wow. Can we get there by train?"),
      ("whatsapp_1", "Yes, there's one at eight: https://example.org/trains"), ("whatsapp_1", "See you at eight!")])
# Instagram is signed out, as its bridge reports it: the last thing that happened there.
chat(tokens, "instagrambot", [], [("instagrambot", "State update for demo: `BAD_CREDENTIALS` (`ig-logged-out`): Signed out")], is_portal=False)
print("Seeded 11 chats")
