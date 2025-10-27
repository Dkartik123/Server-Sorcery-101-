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
COPY config/fail2ban-jail.local /etc/fail2ban/jail.local

# Create app directory
WORKDIR ${APP_HOME}

# Copy requirements and install dependencies
COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY app/app.py .

# Set proper permissions
RUN chown -R ${USER}:${USER} ${APP_HOME}

# Expose ports
EXPOSE 8080 22

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# Security context
USER ${USER}

# Start application
CMD ["python", "app.py"]
