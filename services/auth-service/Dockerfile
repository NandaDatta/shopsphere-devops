# Use Node.js LTS image
FROM node:22-alpine

RUN apk upgrade --no-cache

# Set work directory
WORKDIR /app

# Copy package files
COPY package*.json ./

# Install production dependencies
RUN npm ci --omit=dev \
    && npm cache clean --force \
    && rm -rf /usr/local/lib/node_modules/npm \
              /usr/local/bin/npm \
              /usr/local/bin/npx

# Copy application source code
COPY src ./src

# Create non-root User
USER node

# Expose application port
EXPOSE 5001

# Start application
CMD [ "node", "src/server.js" ]