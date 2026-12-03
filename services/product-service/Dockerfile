# Use node.js LTS image
FROM node:22-alpine

RUN apk upgrade --no-cache

# Create work directory
WORKDIR /app

# Copy package files
COPY package*.json ./

# Install required dependencies only
RUN npm ci --omit=dev \
    && npm cache clean --force \
    && rm -rf /usr/local/lib/node_modules/npm \
              /usr/local/bin/npm \
              /usr/local/bin/npx

# Copy application code
COPY src ./src

# Create a non-root user
USER node

# Expose the port
EXPOSE 5002

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["node", "-e", "require('http').get('http://127.0.0.1:5002/health', (res) => { res.resume(); process.exit(res.statusCode === 200 ? 0 : 1); }).on('error', () => process.exit(1));"]

# Start application
CMD [ "node", "src/server.js" ]