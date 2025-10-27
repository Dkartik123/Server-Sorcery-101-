from flask import Flask, jsonify
from datetime import datetime
import os

app = Flask(__name__)

@app.route('/')
def home():
    return jsonify({
        'message': 'Welcome to Server Sorcery 101 App Server!',
        'status': 'running',
        'timestamp': datetime.now().isoformat()
    })

@app.route('/health')
def health():
    return jsonify({
        'status': 'healthy',
        'service': 'app-server',
        'version': '1.0.0'
    })

# Single health endpoint only at /health (NGINX maps /api/health to this upstream path)

@app.route('/api/data')
def api_data():
    return jsonify({
        'message': 'Data from Application Server',
        'server': os.getenv('HOSTNAME', 'unknown'),
        'environment': os.getenv('APP_ENV', 'production'),
        'timestamp': datetime.now().isoformat(),
        'data': [
            {'id': 1, 'name': 'Item 1', 'value': 100},
            {'id': 2, 'name': 'Item 2', 'value': 200},
            {'id': 3, 'name': 'Item 3', 'value': 300}
        ]
    })

@app.route('/metrics')
def metrics():
    """Simple Prometheus-style metrics endpoint"""
    metrics_data = """
# HELP app_requests_total Total number of requests
# TYPE app_requests_total counter
app_requests_total 42

# HELP app_up Application is up
# TYPE app_up gauge
app_up 1
"""
    return metrics_data, 200, {'Content-Type': 'text/plain'}

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8080, debug=False)
