# Lightweight Alpine Node image
FROM node:20-alpine

WORKDIR /app

# Copy dependency files
COPY package*.json ./

# Install production dependencies
RUN npm ci --omit=dev

# Copy application source
COPY *.js ./

# Expose port (Render uses 10000 by default)
EXPOSE 10000

ENV NODE_ENV=production
USER node

# Start server
CMD ["node", "server.js"]
