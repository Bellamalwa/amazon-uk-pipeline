FROM python:3.12-slim
RUN apt-get update && apt-get install -y default-jdk
ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-arm64
WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY src/ ./src/
COPY sql/ ./sql/
CMD ["python", "src/bronze.py"]
