# Security

Choxieshoot is local-first with no accounts, analytics, telemetry, or background network calls.

- Screenshots, recordings, and settings stay on your Mac.
- Text recognition (Apple Vision) and Video Studio transcription (Apple Speech) run on-device.
- When you open **Browser Studio** (`⌘B`), the local server starts on demand and restricts all editing and export endpoints to loopback (`127.0.0.1`).
- Optional LAN watch links (`/view/<token>`) use unguessable random tokens and are only reachable while Browser Studio is open.
- Nothing is uploaded to the internet unless you explicitly click **Create public link** inside Browser Studio (which uploads that single file on request to generate a temporary shareable URL).
- Temporary files (unsaved recordings and videos copied to the clipboard) live in your user's temporary folder and are removed after three days.

If you find a security problem, please report it privately through [Security → Report a vulnerability](https://github.com/Choxie77/Choxieshoot/security/advisories/new) instead of opening a public issue.
