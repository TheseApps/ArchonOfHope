# Pinned Python so the host's version never matters.
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 ARCHON_VAR=/data

# Unprivileged user; code is owned by root so agents can't modify it.
RUN useradd --create-home --uid 10001 archon && mkdir /data && chown archon /data
WORKDIR /app
COPY --chown=root:root . /app

USER archon
VOLUME ["/data"]
ENTRYPOINT ["python", "run.py"]
CMD ["start"]
