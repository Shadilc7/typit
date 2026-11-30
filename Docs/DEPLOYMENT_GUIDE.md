# Typit — Production VPS Deployment Guide

This guide walks you step-by-step through deploying **Typit** to a brand new Ubuntu VPS (Ubuntu 22.04 LTS or 24.04 LTS) with **Nginx (Reverse Proxy & SSL)**, **Puma (Rails 8 API + ActionCable WebSockets)**, **PostgreSQL**, and the **Vite React Frontend**.

---

## 📋 Architectural Overview

```
                      [ Client Browsers ]
                              │ HTTPS (Port 443) / WSS
                              ▼
                   ┌───────────────────────┐
                   │  Nginx Reverse Proxy  │
                   │   & Certbot SSL       │
                   └──────────┬────────────┘
                              │
          ┌───────────────────┴───────────────────┐
          │                                       │
     (Static Assets)                         (Proxy Pass)
          ▼                                       ▼
┌──────────────────┐                    ┌──────────────────┐
│  React Frontend  │                    │   Puma Backend   │
│   (Vite dist/)   │                    │ (Rails 8 /cable) │
│  /var/www/typit/ │                    │   127.0.0.1:3000 │
│   frontend/dist  │                    └─────────┬────────┘
└──────────────────┘                              │
                                                  ▼
                                        ┌──────────────────┐
                                        │    PostgreSQL    │
                                        │  typit_production│
                                        └──────────────────┘
```

---

## 🛠️ Step 1: Initial VPS Setup & Firewall

Connect to your VPS as root:
```bash
ssh root@YOUR_SERVER_IP
```

### 1.1 Update the system
```bash
sudo apt update && sudo apt upgrade -y
```

### 1.2 Create a dedicated non-root user (e.g. `deploy`)
```bash
sudo adduser deploy
sudo usermod -aG sudo deploy
```

### 1.3 Setup SSH key access for `deploy`
```bash
# Switch to deploy user
su - deploy
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# Copy authorized_keys from root if desired, or add your SSH public key
sudo cp /root/.ssh/authorized_keys ~/.ssh/
sudo chown -R deploy:deploy ~/.ssh
chmod 600 ~/.ssh/authorized_keys
exit
```

### 1.4 Configure UFW Firewall
```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw --force enable
sudo ufw status
```

---

## 📦 Step 2: Install System Dependencies & Runtimes

Log back in as the `deploy` user:
```bash
ssh deploy@YOUR_SERVER_IP
```

### 2.1 Essential Build Tools & Libraries
```bash
sudo apt install -y curl git gnupg2 build-essential libpq-dev libyaml-dev \
  libssl-dev zlib1g-dev libreadline-dev libffi-dev pkg-config libjemalloc2 \
  libvips postgresql-client nginx
```

### 2.2 Install Node.js (v20+ LTS)
```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs
node -v # Should display v20.x.x
npm -v  # Should display v10.x.x
```

### 2.3 Install Ruby 3.3 using `rbenv`
```bash
# Install rbenv & ruby-build
git clone https://github.com/rbenv/rbenv.git ~/.rbenv
echo 'export PATH="$HOME/.rbenv/bin:$PATH"' >> ~/.bashrc
echo 'eval "$(rbenv init - bash)"' >> ~/.bashrc
source ~/.bashrc

git clone https://github.com/rbenv/ruby-build.git "$(rbenv root)"/plugins/ruby-build

# Install Ruby (e.g., 3.3.0 or matching .ruby-version)
rbenv install 3.3.0
rbenv global 3.3.0
ruby -v

# Install Bundler
gem install bundler --no-document
```

---

## 🗄️ Step 3: Install & Configure PostgreSQL

### 3.1 Install PostgreSQL
```bash
sudo apt install -y postgresql postgresql-contrib
sudo systemctl enable postgresql
sudo systemctl start postgresql
```

### 3.2 Create Database User & Database
Replace `YOUR_STRONG_DB_PASSWORD` with a secure password:
```bash
sudo -u postgres psql
```

Inside PostgreSQL prompt:
```sql
CREATE USER typit_user WITH PASSWORD 'YOUR_STRONG_DB_PASSWORD' CREATEDB;
CREATE DATABASE typit_production OWNER typit_user;
\c typit_production
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
\q
```

---

## 📂 Step 4: Clone & Configure the Application

### 4.1 Clone Repository
```bash
sudo mkdir -p /var/www/typit
sudo chown -R deploy:deploy /var/www/typit
cd /var/www/typit

# Clone your repository
git clone https://github.com/Shadilc7/typit.git .
```

### 4.2 Backend Setup & Dependencies
```bash
cd /var/www/typit/backend

# Install production gems
bundle config set --local without 'development test'
bundle install
```

### 4.3 Configure Production Environment
Generate a secure secret key:
```bash
bundle exec rails secret
```

Create `/var/www/typit/backend/.env.production`:
```bash
cat << 'EOF' > /var/www/typit/backend/.env.production
RAILS_ENV=production
RACK_ENV=production
NODE_ENV=production
RAILS_SERVE_STATIC_FILES=true
RAILS_LOG_TO_STDOUT=true
PORT=3000

DATABASE_URL=postgresql://typit_user:YOUR_STRONG_DB_PASSWORD@127.0.0.1:5432/typit_production?pool=10
SECRET_KEY_BASE=YOUR_GENERATED_SECRET_KEY_HERE
EOF
```

### 4.4 Run Database Migrations & Seeds
```bash
cd /var/www/typit/backend
export $(grep -v '^#' .env.production | xargs)
bin/rails db:migrate
bin/rails db:seed
```

---

## ⚙️ Step 5: Configure Backend Systemd Service

Create a systemd service to manage Puma in the background:
```bash
sudo nano /etc/systemd/system/typit-backend.service
```

Paste the following configuration:
```ini
[Unit]
Description=Typit Rails API & ActionCable Puma Server
After=network.target postgresql.service

[Service]
Type=simple
User=deploy
WorkingDirectory=/var/www/typit/backend
EnvironmentFile=/var/www/typit/backend/.env.production
Environment=PATH=/home/deploy/.rbenv/shims:/home/deploy/.rbenv/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=/home/deploy/.rbenv/shims/bundle exec puma -C config/puma.rb -e production -b tcp://127.0.0.1:3000
Restart=always
RestartSec=5
StandardOutput=append:/var/www/typit/backend/log/production.log
StandardError=append:/var/www/typit/backend/log/production.log

[Install]
WantedBy=multi-user.target
```

### Enable & Start Service:
```bash
sudo systemctl daemon-reload
sudo systemctl enable typit-backend
sudo systemctl start typit-backend
sudo systemctl status typit-backend
```

---

## 💻 Step 6: Build the Frontend (React + Vite)

```bash
cd /var/www/typit/frontend

# Install dependencies
npm install

# Build static production bundle into dist/
npm run build
```

Verify that `/var/www/typit/frontend/dist/index.html` exists.

---

## 🌐 Step 7: Configure Nginx as Reverse Proxy & WebSocket Gateway

Create the Nginx site configuration:
```bash
sudo nano /etc/nginx/sites-available/typit
```

Paste the configuration below (replace `yourdomain.com` with your actual domain or VPS IP):
```nginx
map $http_upgrade $connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen 80;
    listen [::]:80;
    server_name yourdomain.com www.yourdomain.com; # Or your VPS IP

    root /var/www/typit/frontend/dist;
    index index.html;

    # Gzip Compression
    gzip on;
    gzip_types text/plain text/css application/json application/javascript text/xml application/xml application/xml+rss text/javascript;

    # Frontend Single Page App (SPA) Routing
    location / {
        try_files $uri $uri/ /index.html;
    }

    # Cache static frontend assets
    location /assets/ {
        expires 1y;
        add_header Cache-Control "public, max-age=31536000, immutable";
    }

    # Rails REST API Gateway
    location /api/ {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    # ActionCable WebSocket Gateway
    location /cable {
        proxy_pass http://127.0.0.1:3000/cable;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        proxy_read_timeout 86400s;
        proxy_send_timeout 86400s;
    }
}
```

### Enable Site and Test Nginx:
```bash
# Enable configuration
sudo ln -s /etc/nginx/sites-available/typit /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default

# Test Nginx syntax
sudo nginx -t

# Reload Nginx
sudo systemctl reload nginx
```

---

## 🔒 Step 8: SSL / HTTPS Setup with Let's Encrypt (Certbot)

If you have connected a domain name pointing to your VPS IP:

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d yourdomain.com -d www.yourdomain.com
```
*Follow the interactive prompt. Certbot will automatically configure HTTPS certificates and auto-renewals in Nginx.*

---

## 🚀 Step 9: How to Deploy Updates in the Future

Whenever you push new code to `main`, update your server with:

```bash
cd /var/www/typit
git pull origin main

# Update backend
cd /var/www/typit/backend
bundle install
export $(grep -v '^#' .env.production | xargs)
bin/rails db:migrate
sudo systemctl restart typit-backend

# Update frontend
cd /var/www/typit/frontend
npm install
npm run build

echo "Deployment complete! 🚀"
```
