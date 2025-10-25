# Application Server Dockerfile
FROM python:3.11-slim

LABEL maintainer="devops@startup.com"
LABEL description="Application Server for Server Sorcery 101"

# Environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    APP_HOME=/app \
    USER=devops \
    UID=1000 \
    GID=1000

# Install system dependencies and security tools
RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-server \
    sudo \
    fail2ban \
    ufw \
    curl \
    vim \
    net-tools \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Create devops user with sudo privileges
RUN groupadd -g ${GID} ${USER} && \
    useradd -m -u ${UID} -g ${GID} -s /bin/bash ${USER} && \
    echo "${USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USER} && \
    chmod 0440 /etc/sudoers.d/${USER}

# Set secure umask
RUN echo "umask 027" >> /etc/profile && \
    echo "umask 027" >> /home/${USER}/.bashrc && \
    echo "umask 027" >> /etc/bash.bashrc

# Configure SSH securely
RUN mkdir -p /var/run/sshd /home/${USER}/.ssh && \
    sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin no/' /etc/ssh/sshd_config && \
    sed -i 's/#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config && \
    sed -i 's/#PubkeyAuthentication yes/PubkeyAuthentication yes/' /etc/ssh/sshd_config && \
    sed -i 's/#Protocol 2/Protocol 2/' /etc/ssh/sshd_config && \
    echo "AllowUsers ${USER}" >> /etc/ssh/sshd_config && \
    chown -R ${USER}:${USER} /home/${USER}/.ssh && \
    chmod 700 /home/${USER}/.ssh

# Configure Fail2Ban
RUN mkdir -p /etc/fail2ban
COPY <<EOF /etc/fail2ban/jail.local
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 5

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
bantime = 7200
EOF

# Create app directory
WORKDIR ${APP_HOME}

# Install Python dependencies
RUN pip install --no-cache-dir \
    Flask==3.0.0 \
    gunicorn==21.2.0 \
    prometheus-client==0.19.0 \
    python-dotenv==1.0.0 \
    requests==2.31.0

# Create application file
COPY <<'EOF' app.py
#!/usr/bin/env python3
"""Application Server - Backend API for Server Sorcery 101"""

import os
import logging
from datetime import datetime
from flask import Flask, jsonify, request
from prometheus_client import Counter, Histogram, generate_latest
import time

logging.basicConfig(
    level=os.getenv('LOG_LEVEL', 'INFO'),
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

app = Flask(__name__)

REQUEST_COUNT = Counter('app_requests_total', 'Total app requests', ['method', 'endpoint', 'status'])
REQUEST_LATENCY = Histogram('app_request_latency_seconds', 'Request latency')

APP_ENV = os.getenv('APP_ENV', 'production')
APP_PORT = int(os.getenv('APP_PORT', 8080))
start_time = datetime.now()
request_counter = 0

@app.before_request
def before_request():
    request.start_time = time.time()

@app.after_request
def after_request(response):
    global request_counter
    request_counter += 1
    request_duration = time.time() - request.start_time
    REQUEST_COUNT.labels(
        method=request.method,
        endpoint=request.endpoint or 'unknown',
        status=response.status_code
    ).inc()
    REQUEST_LATENCY.observe(request_duration)
    return response

@app.route('/')
def index():
    return jsonify({
        'service': 'Application Server',
        'version': '1.0.0',
        'environment': APP_ENV,
        'status': 'running',
        'uptime_seconds': (datetime.now() - start_time).total_seconds()
    })

@app.route('/health')
def health():
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.now().isoformat(),
        'service': 'app-server'
    }), 200

@app.route('/ready')
def ready():
    return jsonify({'status': 'ready', 'timestamp': datetime.now().isoformat()}), 200

@app.route('/api/info')
def info():
    return jsonify({
        'hostname': os.getenv('HOSTNAME', 'unknown'),
        'environment': APP_ENV,
        'version': '1.0.0',
        'uptime_seconds': (datetime.now() - start_time).total_seconds(),
        'total_requests': request_counter,
        'start_time': start_time.isoformat()
    })

@app.route('/api/data')
def get_data():
    return jsonify({
        'message': 'Hello from Application Server!',
        'timestamp': datetime.now().isoformat(),
        'data': {
            'users': 1234,
            'active_sessions': 42,
            'processed_requests': request_counter
        }
    })

@app.route('/api/process', methods=['POST'])
def process_data():
    data = request.get_json() or {}
    logger.info(f"Processing data: {data}")
    time.sleep(0.1)
    return jsonify({
        'status': 'success',
        'message': 'Data processed successfully',
        'processed_at': datetime.now().isoformat(),
        'input': data,
        'result': {'processed': True, 'request_id': f"req-{request_counter}"}
    })

@app.route('/metrics')
def metrics():
    return generate_latest()

@app.errorhandler(404)
def not_found(error):
    return jsonify({'error': 'Not Found', 'message': 'The requested resource was not found', 'path': request.path}), 404

@app.errorhandler(500)
def internal_error(error):
    logger.error(f"Internal server error: {error}")
    return jsonify({'error': 'Internal Server Error', 'message': 'An unexpected error occurred'}), 500

if __name__ == '__main__':
    logger.info(f"Starting Application Server on port {APP_PORT}")
    logger.info(f"Environment: {APP_ENV}")
    app.run(host='0.0.0.0', port=APP_PORT, debug=(APP_ENV == 'development'))
EOF

# Create startup script
COPY <<'EOF' /usr/local/bin/docker-entrypoint.sh
#!/bin/bash
set -e

echo "Starting Application Server..."
echo "User: $(whoami)"
echo "UID: $(id -u)"
echo "GID: $(id -g)"

# Generate SSH keys for devops user if needed
if [ ! -f /home/devops/.ssh/id_rsa ]; then
    sudo -u devops ssh-keygen -t rsa -b 4096 -f /home/devops/.ssh/id_rsa -N "" -C "devops@app-server"
    sudo -u devops cat /home/devops/.ssh/id_rsa.pub >> /home/devops/.ssh/authorized_keys
    sudo chmod 600 /home/devops/.ssh/authorized_keys
fi

exec "$@"
EOF

RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# Set proper permissions
RUN chown -R ${USER}:${USER} ${APP_HOME}

# Expose ports
EXPOSE 8080 22

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# Switch to non-root user
USER ${USER}

# Entrypoint and command
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["python", "app.py"]
