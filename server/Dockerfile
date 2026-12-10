FROM golang:1.24-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /chessd .

FROM alpine:3.20
RUN adduser -D -u 10001 chess && mkdir -p /data && chown chess /data
COPY --from=build /chessd /usr/local/bin/chessd
USER chess
VOLUME /data
EXPOSE 8080
ENTRYPOINT ["chessd", "-addr", ":8080", "-data", "/data/accounts.json"]
