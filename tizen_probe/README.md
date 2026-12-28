# IDLIX TV Test

A small Samsung TV (Tizen 3.0, 2017 or newer) app that finds out what a TV can do before
the real app is written. It is a diagnostic, not a player.

| Row | What it tells you |
|---|---|
| Background service starts | The TV runs our Node.js service with an ordinary certificate |
| Service reaches the backend | DNS, encryption and headers work from the TV |
| TV player plays a sample video | Samsung's player accepts video relayed from `127.0.0.1` |
| Cloudflare check loads | Cloudflare's script runs in this TV's browser (public test key) |
| Check can be done by remote | The box can be ticked without a mouse (public test key) |
| One real title plays | The whole flow, with the backend's real check |
| Video sent from the phone plays | Only runs with **Play from phone** |

The model code, Tizen version and browser version are at the top of the screen.

## Known result: the real check refuses this app

The backend asks for a Cloudflare check before guest playback. Its key only works on the
site's own address, and this app's page runs from `127.0.0.1`, so the last row is expected
to fail with **110200**. This does not depend on the TV: a current desktop Chromium gets the
same answer. The other rows are still worth knowing.

## Play from phone

The phone app can pass the check, so it can do that part and send the TV the video address.
**Play from phone** waits three minutes for one `POST` to `http://<TV IP address>:8130/cast`:

    {"code": "<code on the TV>", "url": "https://...m3u8", "title": "..."}

The film plays to the end. OK pauses, left and right skip 10 seconds, Back stops.

The port is open only while waiting, takes public `https` addresses only, and closes after five
wrong codes. In the phone app, start a title and tap **Send to TV** at the top of the player.

Tried on a computer with the iPhone simulator: a real title played. It is unencrypted H.264 and
AAC in MPEG-TS. The address stops working after 60 minutes, and this app cannot renew it.

## Try it on a computer

    node tools/dev.js

Then open <http://127.0.0.1:8128>. The player there is a stand-in that downloads the video
but shows no picture. `BACKEND`, `SAMPLE` and `CAST_CODE`
override the backend, the sample address and the phone code.

## Install on a TV

1. **Tools.** Install Tizen Studio with the *TV Extensions* and *Samsung Certificate
   Extension* packages (2.0.73 or newer), and put its `tools` and `tools/ide/bin` folders on
   the `PATH`.
2. **TV.** Open Apps, enter `12345`, turn Developer mode on, enter this computer's IP
   address, and restart the TV. Both must be on the same network.
3. **Connect.** `sdb connect <TV IP address>`, then `sdb devices` to see its name.
4. **Certificate.** In Certificate Manager create a *Samsung* > *TV* profile and sign in with
   your Samsung account. The TV must be connected so its ID goes into the certificate. Keep a
   backup of the author certificate.
5. **Build, install, open.**

       tools/package.sh <certificate profile>
       tizen install -n com.idlix.tizen.wgt -s <TV name> -- build
       tizen run -p IdlixProbe.TvTest -s <TV name>

The `com.idlix.tizen.wgt` in a release is unsigned. Sign it with your own profile first:
`tizen package -t wgt -s <certificate profile> -- com.idlix.tizen.wgt`.

If the TV refuses the package or the first row says "launch refused", it may want a
partner-level certificate for background services. That is a result too: note the message.
