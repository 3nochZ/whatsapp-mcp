# WhatsApp MCP server

> **Forked from [lharries/whatsapp-mcp](https://github.com/lharries/whatsapp-mcp).** This fork adds remote deployment support (Streamable HTTP `/mcp` and SSE `/sse` transports, bearer/query-token authentication, browser-based QR pairing, Docker, and Railway persistent volume packaging) and updates `whatsmeow` for current WhatsApp Web compatibility.

This is a Model Context Protocol (MCP) server for WhatsApp.

With this server, you can search and read your personal WhatsApp messages (including images, videos, documents, and audio messages), search your contacts, and send messages to individuals or groups. You can also send media files including images, videos, documents, and audio messages.

It connects to your **personal WhatsApp account** directly via the Whatsapp web multidevice API (using the [whatsmeow](https://github.com/tulir/whatsmeow) library). All your messages are stored locally in a SQLite database and only sent to an LLM (such as Claude) when the agent accesses them through tools (which you control).

Here's an example of what you can do when it's connected to Claude.

![WhatsApp MCP](./example-use.png)

> To get updates on this and other projects I work on [enter your email here](https://docs.google.com/forms/d/1rTF9wMBTN0vPfzWuQa2BjfGKdKIpTbyeKxhPMcEzgyI/preview)

> *Caution:* As with many MCP servers, WhatsApp MCP is subject to [the lethal trifecta](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/). Prompt injection can lead to private data exfiltration.

## Changes from upstream

This fork preserves all upstream MCP tools and local `stdio` mode while making the following changes for remote hosting and compatibility:

- **Added Streamable HTTP (`/mcp`) and SSE (`/sse`) transports with token authentication** (`whatsapp-mcp-server/main.py`, `whatsapp-mcp-server/pyproject.toml`): Upgraded `mcp[cli]` to `>=1.8.0,<2.0.0`, serves both `/mcp` (Streamable HTTP) and `/sse` (`/messages/`) via `uvicorn` on `0.0.0.0:$PORT` when `MCP_TRANSPORT` is `streamable-http`, `http`, or `sse`, disables DNS rebinding protection for reverse-proxied cloud hosting, enforces `MCP_AUTH_TOKEN` via `Authorization: Bearer <token>` or `?token=<token>` on all routes except `/health`, serializes dataclass/datetime tool outputs for Pydantic validation, and exposes `/health` and `/qr`.
- **Added web QR pairing and health endpoints** (`whatsapp-bridge/main.go`): Starts the bridge REST server on `:8080` before the QR pairing loop, adds `GET /health` and `GET /qr` (checking `client.IsLoggedIn()` and rendering a scannable PNG QR page or JSON), and loops to refresh expired QR codes instead of exiting on timeout.
- **Updated `whatsmeow` and Go toolchain** (`whatsapp-bridge/go.mod`, `whatsapp-bridge/main.go`): Upgraded `go.mau.fi/whatsmeow` from the pinned March 2025 commit (which failed with `405 Client outdated`) to `v0.0.0-20261127144454-3fe87b230cba` on Go 1.26, and updated `client.Download`, `sqlstore.New`, `container.GetFirstDevice`, `client.GetGroupInfo`, and `client.Store.Contacts.GetContact` to pass `context.Context`.
- **Added single-container Docker and Railway packaging** (`Dockerfile`, `start.sh`, `.dockerignore`): Packages the CGO-compiled Go bridge, Python MCP server (`uv`), and `ffmpeg` into one container so both runtimes share `/app/whatsapp-bridge/store`.
- **Removed `stdio`-only assumption**: Remote deployments no longer require local `stdio` pipes or terminal-only QR scanning. (Local `stdio` mode remains the default when `MCP_TRANSPORT` is unset.)

## Cloud deployment (Docker and Railway)

1. **Deploy the container** using the root `Dockerfile` and `start.sh`.
2. **Attach a persistent volume** mounted at `/app/whatsapp-bridge/store` so `whatsapp.db` (session) and `messages.db` (message history) survive redeploys.
3. **Set environment variables**:
   - `MCP_TRANSPORT=streamable-http` (any of `streamable-http`, `http`, or `sse` enables both `/mcp` and `/sse`)
   - `PORT=8000` (or your platform's assigned port)
   - `MCP_AUTH_TOKEN=<strong-random-token>`
4. **Pair WhatsApp**: Open `https://<your-domain>/qr?token=<MCP_AUTH_TOKEN>` in a browser and scan the QR code in **WhatsApp** > **Linked Devices** > **Link a Device**.
5. **Connect your MCP client**:
   - **Streamable HTTP (Gemini Web and modern MCP clients):**
     - Using a query token (for connectors without static Bearer header fields, such as Gemini Web): `https://<your-domain>/mcp?token=<MCP_AUTH_TOKEN>`
     - Using a header: `https://<your-domain>/mcp` with `Authorization: Bearer <MCP_AUTH_TOKEN>`
   - **SSE (legacy MCP clients / `mcp-remote`):**
     - `https://<your-domain>/sse` with `Authorization: Bearer <MCP_AUTH_TOKEN>` (or `?token=<MCP_AUTH_TOKEN>`)

> **Note on remote media tools:** `download_media`, `send_file`, and `send_audio_message` read and write files on the container filesystem (`whatsapp-bridge/store/`). Text messaging, contact search, and message history queries work remotely over Streamable HTTP or SSE without local file access.

## Installation

### Prerequisites

- Go
- Python 3.6+
- Anthropic Claude Desktop app (or Cursor)
- UV (Python package manager), install with `curl -LsSf https://astral.sh/uv/install.sh | sh`
- FFmpeg (_optional_) - Only needed for audio messages. If you want to send audio files as playable WhatsApp voice messages, they must be in `.ogg` Opus format. With FFmpeg installed, the MCP server will automatically convert non-Opus audio files. Without FFmpeg, you can still send raw audio files using the `send_file` tool.

### Steps

1. **Clone this repository**

   ```bash
   git clone https://github.com/3nochZ/whatsapp-mcp.git
   cd whatsapp-mcp
   ```

2. **Run the WhatsApp bridge**

   Navigate to the whatsapp-bridge directory and run the Go application:

   ```bash
   cd whatsapp-bridge
   go run main.go
   ```

   The first time you run it, you will be prompted to scan a QR code. Scan the QR code with your WhatsApp mobile app to authenticate.

   After approximately 20 days, you will might need to re-authenticate.

3. **Connect to the MCP server**

   Copy the below json with the appropriate {{PATH}} values:

   ```json
   {
     "mcpServers": {
       "whatsapp": {
         "command": "{{PATH_TO_UV}}", // Run `which uv` and place the output here
         "args": [
           "--directory",
           "{{PATH_TO_SRC}}/whatsapp-mcp/whatsapp-mcp-server", // cd into the repo, run `pwd` and enter the output here + "/whatsapp-mcp-server"
           "run",
           "main.py"
         ]
       }
     }
   }
   ```

   For **Claude**, save this as `claude_desktop_config.json` in your Claude Desktop configuration directory at:

   ```
   ~/Library/Application Support/Claude/claude_desktop_config.json
   ```

   For **Cursor**, save this as `mcp.json` in your Cursor configuration directory at:

   ```
   ~/.cursor/mcp.json
   ```

4. **Restart Claude Desktop / Cursor**

   Open Claude Desktop and you should now see WhatsApp as an available integration.

   Or restart Cursor.

### Windows Compatibility

If you're running this project on Windows, be aware that `go-sqlite3` requires **CGO to be enabled** in order to compile and work properly. By default, **CGO is disabled on Windows**, so you need to explicitly enable it and have a C compiler installed.

#### Steps to get it working:

1. **Install a C compiler**  
   We recommend using [MSYS2](https://www.msys2.org/) to install a C compiler for Windows. After installing MSYS2, make sure to add the `ucrt64\bin` folder to your `PATH`.  
   → A step-by-step guide is available [here](https://code.visualstudio.com/docs/cpp/config-mingw).

2. **Enable CGO and run the app**

   ```bash
   cd whatsapp-bridge
   go env -w CGO_ENABLED=1
   go run main.go
   ```

Without this setup, you'll likely run into errors like:

> `Binary was compiled with 'CGO_ENABLED=0', go-sqlite3 requires cgo to work.`

## Architecture Overview

This application consists of two main components:

1. **Go WhatsApp Bridge** (`whatsapp-bridge/`): A Go application that connects to WhatsApp's web API, handles authentication via QR code, and stores message history in SQLite. It serves as the bridge between WhatsApp and the MCP server.

2. **Python MCP Server** (`whatsapp-mcp-server/`): A Python server implementing the Model Context Protocol (MCP), which provides standardized tools for Claude to interact with WhatsApp data and send/receive messages.

### Data Storage

- All message history is stored in a SQLite database within the `whatsapp-bridge/store/` directory
- The database maintains tables for chats and messages
- Messages are indexed for efficient searching and retrieval

## Usage

Once connected, you can interact with your WhatsApp contacts through Claude, leveraging Claude's AI capabilities in your WhatsApp conversations.

### MCP Tools

Claude can access the following tools to interact with WhatsApp:

- **search_contacts**: Search for contacts by name or phone number
- **list_messages**: Retrieve messages with optional filters and context
- **list_chats**: List available chats with metadata
- **get_chat**: Get information about a specific chat
- **get_direct_chat_by_contact**: Find a direct chat with a specific contact
- **get_contact_chats**: List all chats involving a specific contact
- **get_last_interaction**: Get the most recent message with a contact
- **get_message_context**: Retrieve context around a specific message
- **send_message**: Send a WhatsApp message to a specified phone number or group JID
- **send_file**: Send a file (image, video, raw audio, document) to a specified recipient
- **send_audio_message**: Send an audio file as a WhatsApp voice message (requires the file to be an .ogg opus file or ffmpeg must be installed)
- **download_media**: Download media from a WhatsApp message and get the local file path

### Media Handling Features

The MCP server supports both sending and receiving various media types:

#### Media Sending

You can send various media types to your WhatsApp contacts:

- **Images, Videos, Documents**: Use the `send_file` tool to share any supported media type.
- **Voice Messages**: Use the `send_audio_message` tool to send audio files as playable WhatsApp voice messages.
  - For optimal compatibility, audio files should be in `.ogg` Opus format.
  - With FFmpeg installed, the system will automatically convert other audio formats (MP3, WAV, etc.) to the required format.
  - Without FFmpeg, you can still send raw audio files using the `send_file` tool, but they won't appear as playable voice messages.

#### Media Downloading

By default, just the metadata of the media is stored in the local database. The message will indicate that media was sent. To access this media you need to use the download_media tool which takes the `message_id` and `chat_jid` (which are shown when printing messages containing the meda), this downloads the media and then returns the file path which can be then opened or passed to another tool.

## Technical Details

1. Claude sends requests to the Python MCP server
2. The MCP server queries the Go bridge for WhatsApp data or directly to the SQLite database
3. The Go accesses the WhatsApp API and keeps the SQLite database up to date
4. Data flows back through the chain to Claude
5. When sending messages, the request flows from Claude through the MCP server to the Go bridge and to WhatsApp

## Troubleshooting

- If you encounter permission issues when running uv, you may need to add it to your PATH or use the full path to the executable.
- Make sure both the Go application and the Python server are running for the integration to work properly.

### Authentication Issues

- **QR Code Not Displaying**: If the QR code doesn't appear, try restarting the authentication script. If issues persist, check if your terminal supports displaying QR codes.
- **WhatsApp Already Logged In**: If your session is already active, the Go bridge will automatically reconnect without showing a QR code.
- **Device Limit Reached**: WhatsApp limits the number of linked devices. If you reach this limit, you'll need to remove an existing device from WhatsApp on your phone (Settings > Linked Devices).
- **No Messages Loading**: After initial authentication, it can take several minutes for your message history to load, especially if you have many chats.
- **WhatsApp Out of Sync**: If your WhatsApp messages get out of sync with the bridge, delete both database files (`whatsapp-bridge/store/messages.db` and `whatsapp-bridge/store/whatsapp.db`) and restart the bridge to re-authenticate.

For additional Claude Desktop integration troubleshooting, see the [MCP documentation](https://modelcontextprotocol.io/quickstart/server#claude-for-desktop-integration-issues). The documentation includes helpful tips for checking logs and resolving common issues.
