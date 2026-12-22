# AtLast GPU worker (self-hosted AI portraits)

Our own portrait engine: the open model **Qwen-Image-Edit-2511** (Apache 2.0, commercial use allowed)
on a rented GPU. Once it runs, AI looks cost no per-picture fee to anyone; you pay only for the GPU.

**When to switch:** from about 20,000 AI pictures a month (see the launch plan). Below that, Replicate is
cheaper because you pay nothing when nobody is using the app.

## 1. Rent a GPU

Any provider with NVIDIA GPUs works (RunPod, Modal, Lambda, Vast, AWS/GCP). Pick:

| GPU | Memory | Setting | Speed (rough) |
|---|---|---|---|
| H100 / A100 80 GB | 80 GB | default | ~10-20 s a picture |
| L40S / A6000 | 48 GB | default | ~20-40 s a picture |
| RTX 4090 / L4 | 24 GB | `CPU_OFFLOAD=1` | 1-2 min a picture (testing only) |

Give it at least 100 GB of disk for the model.

## 2. Run the worker

```bash
docker build -t atlast-gpu-worker .
docker run --gpus all -p 8080:8080 -v atlast-models:/models \
  -e WORKER_TOKEN=<make-a-long-random-password> atlast-gpu-worker
```

The first start downloads the model (about 60 GB) and takes a while. `GET /health` says
`"ready": true` when it can make pictures.

## 3. Point the studio at it

In the studio's environment (deploy/.env, or your Terminal before starting it):

```bash
export SELFHOST_URL=https://<your-gpu-worker-address>
export SELFHOST_TOKEN=<the same long random password>
```

Restart the studio. `GET /api/me` now shows `"ai_provider": "selfhost"`. To go back to Replicate,
remove `SELFHOST_URL` (or set `AI_PROVIDER=replicate`) and restart.

## Notes

- Use HTTPS (put it behind Caddy like the studio, or use your GPU provider's HTTPS address).
- One GPU makes one picture at a time. For more people at once, run more workers behind a load
  balancer, or use a pay-per-second serverless GPU service.
- Check the likeness on 20-30 different faces before switching all users over.
