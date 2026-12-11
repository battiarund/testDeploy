FROM nginx:alpine
RUN apk add --no-cache openssl
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY 40-gen-cert.sh /docker-entrypoint.d/40-gen-cert.sh
RUN chmod +x /docker-entrypoint.d/40-gen-cert.sh
