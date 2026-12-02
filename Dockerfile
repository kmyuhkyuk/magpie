FROM --platform=$BUILDPLATFORM golang:1.26-alpine AS build

WORKDIR /src

COPY go.mod go.sum ./
COPY third_party ./third_party
RUN go mod download

COPY . .

ARG VERSION=dev
ARG TARGETOS
ARG TARGETARCH
ARG TARGETVARIANT
# grpcnotrace: as LEAN in the Makefile.
RUN CGO_ENABLED=0 GOOS=${TARGETOS} GOARCH=${TARGETARCH} GOARM=${TARGETVARIANT#v} \
    go build -tags nogui,grpcnotrace -trimpath \
      -ldflags "-s -w -X main.version=${VERSION}" -o /out/magpie .

FROM kmyuhkyuk/magpie-base-slim:latest

ARG TARGETARCH

USER root
COPY --link --from=build /out/magpie /magpie
COPY setup-armv7-bun.sh /tmp/setup-armv7-bun.sh
RUN sh /tmp/setup-armv7-bun.sh && rm -f /tmp/setup-armv7-bun.sh
# magpie on PATH, so `magpie accounts add …` works in that terminal
RUN ln -s /magpie /usr/local/bin/magpie
USER nonroot

ENV MAGPIE_ADDR=0.0.0.0:3425

VOLUME /config

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["/magpie", "healthcheck"]

EXPOSE 3425 3430

ENTRYPOINT ["/magpie"]
CMD ["serve"]