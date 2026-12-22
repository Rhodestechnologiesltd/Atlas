FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg libglib2.0-0 && rm -rf /var/lib/apt/lists/*
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY engine engine
COPY app app
COPY assets assets
ENV REELS_DATA=/data
VOLUME /data
EXPOSE 8000
# One worker per 2 CPU cores is a good start; a 30 s reel takes ~1 min on 2 cores.
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]
