# AtLast GPU worker. Needs an NVIDIA GPU with 48-80 GB (A6000 / L40S / A100 / H100),
# or 24-40 GB with CPU_OFFLOAD=1 (slower). First start downloads the model (~60 GB) into /models.
FROM pytorch/pytorch:2.5.1-cuda12.4-cudnn9-runtime
ENV HF_HOME=/models PYTHONUNBUFFERED=1
WORKDIR /worker
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY server.py .
EXPOSE 8080
CMD ["uvicorn", "server:app", "--host", "0.0.0.0", "--port", "8080"]
