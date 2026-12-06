FROM nginx:alpine
# domyślne wartości dla docker compose; w Azure ACI nadpisywane zmiennymi środowiskowymi
ENV BACKEND_HOST=backend \
    BACKEND_PORT=5000 \
    DNS_RESOLVER=127.0.0.11
COPY default.conf.template /etc/nginx/templates/default.conf.template
COPY index.html app.js style.css favicon.svg /usr/share/nginx/html/
