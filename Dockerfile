# Stage 1: Build Go WhatsApp bridge with CGO enabled for go-sqlite3
FROM golang:1.24-bookworm AS bridge-builder

ENV GOTOOLCHAIN=auto
WORKDIR /src/whatsapp-bridge
COPY whatsapp-bridge/go.mod whatsapp-bridge/go.sum ./
RUN go mod download

COPY whatsapp-bridge/ ./
RUN CGO_ENABLED=1 GOOS=linux go build -o /out/whatsapp-bridge .

# Stage 2: Runtime with Python 3.11, uv, ffmpeg, and Go bridge binary
FROM python:3.11-slim-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    ffmpeg \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv

WORKDIR /app

# Copy compiled bridge binary
RUN mkdir -p /app/whatsapp-bridge/store
COPY --from=bridge-builder /out/whatsapp-bridge /app/whatsapp-bridge/whatsapp-bridge

# Install Python MCP server dependencies
COPY whatsapp-mcp-server /app/whatsapp-mcp-server
WORKDIR /app/whatsapp-mcp-server
RUN uv sync --frozen --no-dev

WORKDIR /app
COPY start.sh /app/start.sh
RUN chmod +x /app/start.sh

ENV MCP_TRANSPORT=sse
ENV HOST=0.0.0.0
ENV PYTHONUNBUFFERED=1

CMD ["/app/start.sh"]
