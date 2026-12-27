# ---------- build stage ----------
FROM --platform=$BUILDPLATFORM node:26-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS build

WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts
COPY . .
RUN npm run build

# ---------- runtime stage ----------
# Runs as UID 101. With a read-only root filesystem, mount writable volumes at
# /tmp and /etc/nginx/conf.d (the entrypoint renders the template there).
FROM nginxinc/nginx-unprivileged:mainline-alpine-slim@sha256:a8cb0f33d51fa107c96fd2bd3a71aaf564ec131e9d2bdf8700944f0ed8b170d7
# Pick up Alpine security fixes released after the base image was built.
USER root
RUN apk upgrade --no-cache
# The second variable makes the entrypoint set NGINX_LOCAL_RESOLVERS.
ENV BACKEND_URL=http://backend:8080 NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /src/dist /usr/share/nginx/html
EXPOSE 8080
USER 101:101
