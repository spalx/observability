FROM python:3.15.3-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY backup_monitor/ backup_monitor/

USER 65534:65534
EXPOSE 9340
CMD ["python", "-m", "backup_monitor"]
