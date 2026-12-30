FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY src/ ./src/
ENV PYTHONPATH=/app/src
USER 1000
EXPOSE 8080
CMD ["gunicorn", "-b", "0.0.0.0:8080", "inventory.api:create_app()"]
