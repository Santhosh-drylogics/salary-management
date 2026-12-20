# Development image for the Vite dev server (used by docker-compose.yml).
FROM node:25-slim

RUN npm install -g pnpm@10.26.0

WORKDIR /app
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile

COPY . .

EXPOSE 5173
# Install on start too: the node_modules volume outlives the image, so packages added to the
# lockfile later would otherwise be missing (a no-op when nothing changed).
ENV CI=true
CMD ["sh", "-c", "pnpm install --frozen-lockfile --prefer-offline && exec pnpm dev --host 0.0.0.0 --port 5173"]
