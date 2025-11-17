#!/bin/bash

# =============================================================================
# HouseScanner Port Forward Script
# =============================================================================
# Set up port forwarding for easy local access to services

set -eo pipefail  # Removed -u flag to allow unset variables in associative arrays

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

# Parse arguments - support both ENV as first arg or as environment variable
if [[ "$1" == "dev" ]] || [[ "$1" == "prod" ]]; then
    ENV="$1"
    shift  # Remove environment from arguments
else
    ENV="${ENV:-dev}"
fi

NAMESPACE="housescanner-$ENV"
MONITORING_NAMESPACE="monitoring-$ENV"

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Port forwarding configurations (service:local_port:remote_port:service_name:namespace)
PORT_FORWARD_CONFIGS=(
    "frontend:3001:80:housescanner-client-pwa-service:$NAMESPACE"
    "backend:3000:3000:housescanner-backend-service:$NAMESPACE"
    "agents:8000:8000:housescanner-agents-service-service:$NAMESPACE"
    "postgres:5432:5432:housescanner-postgres-service:$NAMESPACE"
    "redis:6379:6379:housescanner-redis-service:$NAMESPACE"
    "minio:9000:9000:housescanner-minio-service:$NAMESPACE"
    "minio-console:9001:9001:housescanner-minio-service:$NAMESPACE"
    "grafana:3002:80:monitoring-grafana:$MONITORING_NAMESPACE"
    "prometheus:9090:9090:monitoring-kube-prometheus-prometheus:$MONITORING_NAMESPACE"
)

# Get port forward config for a service
get_service_config() {
    local target_service="$1"
    for config in "${PORT_FORWARD_CONFIGS[@]}"; do
        local service_name=$(echo "$config" | cut -d':' -f1)
        if [[ "$service_name" == "$target_service" ]]; then
            echo "$config"
            return 0
        fi
    done
    return 1
}

# Start port forwarding for a service
port_forward_service() {
    local service="$1"
    local config=$(get_service_config "$service")
    
    if [[ -z "$config" ]]; then
        log_error "Unknown service: $service"
        return 1
    fi
    
    local service_key=$(echo "$config" | cut -d':' -f1)
    local local_port=$(echo "$config" | cut -d':' -f2)
    local remote_port=$(echo "$config" | cut -d':' -f3)
    local service_name=$(echo "$config" | cut -d':' -f4)
    local namespace=$(echo "$config" | cut -d':' -f5)
    
    log_info "Port forwarding $service: localhost:$local_port -> $service_name:$remote_port"
    
    # Check if service exists
    if ! kubectl get service "$service_name" -n "$namespace" >/dev/null 2>&1; then
        log_warning "Service $service_name not found in namespace $namespace, skipping..."
        return 1
    fi
    
    # Start port forwarding in background
    kubectl port-forward service/"$service_name" "$local_port:$remote_port" -n "$namespace" > "/tmp/housescanner-pf-$service.log" 2>&1 &
    local pid=$!
    
    # Give it a moment to start
    sleep 2
    
    # Check if it's running
    if kill -0 $pid 2>/dev/null; then
        log_success "$service available at http://localhost:$local_port"
        echo $pid > "/tmp/housescanner-pf-$service.pid"
        return 0
    else
        log_warning "Failed to start port forwarding for $service"
        return 1
    fi
}

# Start all port forwards
start_all() {
    log_info "Starting port forwarding for all HouseScanner services"
    echo "================================================================"
    
    # Check if namespace exists
    if ! kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
        log_error "Namespace $NAMESPACE not found"
        log_info "Deploy first with: make dev-start"
        exit 1
    fi
    
    local started=0
    
    for config in "${PORT_FORWARD_CONFIGS[@]}"; do
        local service=$(echo "$config" | cut -d':' -f1)
        if port_forward_service "$service"; then
            started=$((started + 1))
        fi
    done
    
    echo "================================================================"
    log_success "Started port forwarding for $started services"
    
    if [[ $started -gt 0 ]]; then
        echo ""
        log_info "Access URLs:"
        echo "  Frontend:      http://localhost:3001"
        echo "  Backend API:   http://localhost:3000"
        echo "  Agents API:    http://localhost:8000"
        echo "  PostgreSQL:    localhost:5432"
        echo "  Redis:         localhost:6379"
        echo "  MinIO API:     http://localhost:9000"
        echo "  MinIO Console: http://localhost:9001"
        echo "  Grafana:       http://localhost:3002 (admin/admin123)"
        echo "  Prometheus:    http://localhost:9090"
        echo "  Agents API:    http://localhost:8000"
        echo "  PostgreSQL:    localhost:5432"
        echo "  Redis:         localhost:6379"
        echo "  MinIO API:     http://localhost:9000"
        echo "  MinIO Console: http://localhost:9001"
        echo ""
        log_info "Port forwards are running in background"
        log_info "Stop with: make dev-ports-stop"
        log_info "Check status: make dev-ports-status"
    fi
}

# Stop all port forwards
stop_all() {
    log_info "Stopping all port forwards..."
    
    for config in "${PORT_FORWARD_CONFIGS[@]}"; do
        local service=$(echo "$config" | cut -d':' -f1)
        local pid_file="/tmp/housescanner-pf-$service.pid"
        if [[ -f "$pid_file" ]]; then
            local pid
            pid=$(cat "$pid_file")
            if kill -0 "$pid" 2>/dev/null; then
                kill "$pid" 2>/dev/null || true
                log_info "Stopped port forwarding for $service"
            fi
            rm -f "$pid_file"
        fi
    done
    
    # Also kill any kubectl port-forward processes for our namespaces
    pkill -f "kubectl port-forward.*$NAMESPACE" 2>/dev/null || true
    pkill -f "kubectl port-forward.*$MONITORING_NAMESPACE" 2>/dev/null || true
    
    log_success "All port forwards stopped"
}

# Show status of port forwards
show_status() {
    log_info "Port forwarding status:"
    echo ""
    
    local active=0
    
    for config in "${PORT_FORWARD_CONFIGS[@]}"; do
        local service=$(echo "$config" | cut -d':' -f1)
        local local_port=$(echo "$config" | cut -d':' -f2)
        local remote_port=$(echo "$config" | cut -d':' -f3)
        local service_name=$(echo "$config" | cut -d':' -f4)
        local pid_file="/tmp/housescanner-pf-$service.pid"
        
        if [[ -f "$pid_file" ]]; then
            local pid
            pid=$(cat "$pid_file")
            if kill -0 "$pid" 2>/dev/null; then
                echo "  ✅ $service: localhost:$local_port -> $service_name:$remote_port (PID: $pid)"
                active=$((active + 1))
            else
                echo "  ❌ $service: not running (stale PID file)"
                rm -f "$pid_file"
            fi
        else
            echo "  ⚪ $service: not running"
        fi
    done
    
    echo ""
    if [[ $active -eq 0 ]]; then
        log_info "No active port forwards. Start with: make dev-ports"
    else
        log_success "$active port forwards active"
        echo ""
        log_info "Access URLs:"
        echo "  Frontend:      http://localhost:3001"
        echo "  Backend API:   http://localhost:3000"
        echo "  Agents API:    http://localhost:8000"
    fi
}

# Start specific service
start_service() {
    local service="$1"
    local config=$(get_service_config "$service")
    
    if [[ -z "$config" ]]; then
        log_error "Unknown service: $service"
        log_info "Available services:"
        for cfg in "${PORT_FORWARD_CONFIGS[@]}"; do
            echo "  - $(echo "$cfg" | cut -d':' -f1)"
        done
        exit 1
    fi
    
    port_forward_service "$service"
    
    if [[ $? -eq 0 ]]; then
        log_info "Press Ctrl+C to stop"
        trap "stop_service $service" INT
        wait
    fi
}

# Stop specific service
stop_service() {
    local service="$1"
    local pid_file="/tmp/housescanner-pf-$service.pid"
    
    if [[ -f "$pid_file" ]]; then
        local pid
        pid=$(cat "$pid_file")
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid"
            log_info "Stopped port forwarding for $service"
        fi
        rm -f "$pid_file"
    else
        log_info "Port forwarding for $service was not running"
    fi
}

# Handle arguments
case "${1:-start}" in
    start)
        start_all
        ;;
    stop)
        stop_all
        ;;
    status)
        show_status
        ;;
    frontend|backend|agents|postgres|redis|minio|minio-console|grafana|prometheus)
        start_service "$1"
        ;;
    -h|--help)
        cat << 'EOF'
HouseScanner Port Forward Script

USAGE:
    ./port-forward.sh [COMMAND|SERVICE]

COMMANDS:
    start       Start port forwarding for all services (default)
    stop        Stop all port forwarding
    status      Show port forwarding status

SERVICES:
    frontend         Port forward frontend (3001)
    backend          Port forward backend API (3000)
    agents           Port forward agents API (8000)
    postgres         Port forward PostgreSQL (5432)
    redis            Port forward Redis (6379)
    minio            Port forward MinIO API (9000)
    minio-console    Port forward MinIO Console (9001)
    grafana          Port forward Grafana (3002)
    prometheus       Port forward Prometheus (9090)

EXAMPLES:
    ./port-forward.sh              # Start all
    ./port-forward.sh backend      # Just backend
    ./port-forward.sh grafana      # Just Grafana
    ./port-forward.sh stop         # Stop all
    ./port-forward.sh status       # Check status
EOF
        ;;
    *)
        log_error "Unknown command: $1"
        log_info "Use --help for usage information"
        exit 1
        ;;
esac