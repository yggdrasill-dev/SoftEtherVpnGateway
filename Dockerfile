FROM softethervpn/vpnclient@sha256:964361f622c650a8823bb48116b2b5bf88120b64cd1a1a5076cab59cfa2801cc

RUN apk add --no-cache iproute2

COPY start-vpnclient.sh /usr/local/bin/start-vpnclient.sh
CMD ["/bin/sh", "/usr/local/bin/start-vpnclient.sh"]
