# Stage 1: Build
FROM node:20-alpine AS builder

WORKDIR /app

# Install dependencies first (layer cached separately from source)
COPY package.json package-lock.json ./
RUN npm ci --legacy-peer-deps

# GitLab host served through the same-origin /api/v4 proxy (empty = no proxy)
ARG GITLAB_PROXY_HOST=
ENV VITE_GITLAB_PROXY_HOST=$GITLAB_PROXY_HOST

# Copy source and build
COPY . .
RUN npm run build

# Stage 2: Serve with nginx
FROM nginx:alpine AS runner

# Replace the default global nginx config with one that:
#   - Has no 'user' directive (not valid when process isn't started as root)
#   - Sets pid and all temp paths inside /tmp (always writable by nginx user)
COPY nginx.conf /etc/nginx/nginx.conf

# Server block (vhost)
COPY nginx-vhost.conf /etc/nginx/conf.d/default.conf

# Render the proxy location only when a host is set; trailing slash stripped so nginx forwards the raw URI
ARG GITLAB_PROXY_HOST=
COPY nginx-gitlab-proxy.conf.template /tmp/gitlab-proxy.conf.template
RUN mkdir -p /etc/nginx/snippets \
 && if [ -n "$GITLAB_PROXY_HOST" ]; then \
      GITLAB_PROXY_HOST="${GITLAB_PROXY_HOST%/}" envsubst '${GITLAB_PROXY_HOST}' \
        < /tmp/gitlab-proxy.conf.template > /etc/nginx/snippets/gitlab-proxy.conf; \
    fi \
 && rm /tmp/gitlab-proxy.conf.template

# Copy built assets and set ownership for the nginx user
COPY --from=builder /app/dist /usr/share/nginx/html

RUN chown -R nginx:nginx /usr/share/nginx/html \
 && chown -R nginx:nginx /var/cache/nginx \
 && chown -R nginx:nginx /var/log/nginx

USER nginx

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1/health || exit 1

CMD ["nginx", "-g", "daemon off;"]
