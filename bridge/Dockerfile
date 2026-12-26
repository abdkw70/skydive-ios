FROM tailscale/tailscale:stable AS ts
RUN mkdir -p /out && cp "$(command -v tailscale)" "$(command -v tailscaled)" /out/
FROM python:3.12-slim
COPY --from=ts /out/ /usr/local/bin/
RUN useradd -m -u 1000 app
WORKDIR /home/app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py *.html *.js *.webmanifest *.svg start.sh ./
USER app
EXPOSE 7860
CMD ["sh","start.sh"]
