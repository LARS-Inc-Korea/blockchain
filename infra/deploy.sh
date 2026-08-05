#!/bin/bash

# LARS Blockchain Network — AWS ECS Deployment Script
# Hyperledger Fabric을 AWS ECS Fargate에 배포

set -e

# ─────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────

REGION="ap-northeast-2"
ENVIRONMENT="production"
STACK_NAME="lars-blockchain-network"
ECR_REPOSITORY="lars-blockchain"
IMAGE_TAG="latest"
TASK_CPU="512"
TASK_MEMORY="1024"
DESIRED_COUNT="1"
LAUNCH_TYPE="${LAUNCH_TYPE:-FARGATE}"
DD_SITE="${DD_SITE:-datadoghq.com}"
DD_ENV="${DD_ENV:-production}"
DD_VERSION="${DD_VERSION:-latest}"
DD_API_KEY_SECRET_ARN="${DD_API_KEY_SECRET_ARN:-}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# ─────────────────────────────────────────────────────────────────
# Functions
# ─────────────────────────────────────────────────────────────────

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

resolve_private_network_configuration() {
    local vpc_id private_subnet_ids security_group_id

    vpc_id=$(aws ec2 describe-vpcs \
        --filters "Name=isDefault,Values=true" \
        --query "Vpcs[0].VpcId" --output text --region "${REGION}")

    if [ -z "${vpc_id}" ] || [ "${vpc_id}" = "None" ]; then
        log_error "Default VPC not found"
        exit 1
    fi

    private_subnet_ids=$(aws ec2 describe-subnets \
        --filters "Name=vpc-id,Values=${vpc_id}" \
        --query "Subnets[?MapPublicIpOnLaunch==\`false\`].SubnetId" \
        --output text --region "${REGION}" | tr '\t' ',')

    if [ -z "${private_subnet_ids}" ] || [ "${private_subnet_ids}" = "None" ]; then
        log_error "Private subnets not found. Create private subnets with NAT access before deploying ECS services."
        exit 1
    fi

    security_group_id=$(aws ec2 describe-security-groups \
        --filters "Name=vpc-id,Values=${vpc_id}" "Name=group-name,Values=default" \
        --query "SecurityGroups[0].GroupId" --output text --region "${REGION}")

    if [ -z "${security_group_id}" ] || [ "${security_group_id}" = "None" ]; then
        log_error "Default security group not found"
        exit 1
    fi

    ECS_NETWORK_CONFIGURATION="awsvpcConfiguration={subnets=[${private_subnet_ids}],securityGroups=[${security_group_id}],assignPublicIp=DISABLED}"
}

check_prerequisites() {
    log_info "Checking prerequisites..."

    # Check AWS CLI
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed"
        exit 1
    fi

    # Check Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed"
        exit 1
    fi

    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials are not configured"
        exit 1
    fi

    if [ -z "${DD_API_KEY_SECRET_ARN}" ]; then
        log_error "DD_API_KEY_SECRET_ARN is required for Datadog Agent monitoring"
        exit 1
    fi

    log_info "✅ All prerequisites met"
}

create_log_groups() {
    log_info "Creating CloudWatch log groups..."

    for group in \
        "/ecs/${STACK_NAME}-orderer" \
        "/ecs/${STACK_NAME}-peer" \
        "/ecs/${STACK_NAME}-orderer-datadog-agent" \
        "/ecs/${STACK_NAME}-peer-datadog-agent"; do
        aws logs create-log-group \
            --log-group-name "${group}" \
            --region "${REGION}" 2>/dev/null || true
    done

    log_info "✅ Log groups ready"
}

build_docker_image() {
    log_info "Building Docker image..."

    # Build Orderer image
    docker build -f Dockerfile.orderer -t "${ECR_REPOSITORY}:orderer-${IMAGE_TAG}" .

    # Build Peer image
    docker build -f Dockerfile.peer -t "${ECR_REPOSITORY}:peer-${IMAGE_TAG}" .

    # Build CA image
    docker build -f Dockerfile.ca -t "${ECR_REPOSITORY}:ca-${IMAGE_TAG}" .

    log_info "✅ Docker images built successfully"
}

push_to_ecr() {
    log_info "Pushing images to ECR..."

    # Get AWS Account ID
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_URL="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"

    # Login to ECR
    aws ecr get-login-password --region "${REGION}" | \
        docker login --username AWS --password-stdin "${ECR_URL}"

    # Create ECR repository if it doesn't exist
    if ! aws ecr describe-repositories --repository-names "${ECR_REPOSITORY}" \
        --region "${REGION}" &> /dev/null; then
        log_info "Creating ECR repository..."
        aws ecr create-repository \
            --repository-name "${ECR_REPOSITORY}" \
            --region "${REGION}"
    fi

    # Push images
    for image in orderer peer ca; do
        local image_uri="${ECR_URL}/${ECR_REPOSITORY}:${image}-${IMAGE_TAG}"
        docker tag "${ECR_REPOSITORY}:${image}-${IMAGE_TAG}" "${image_uri}"
        docker push "${image_uri}"
        log_info "✅ Pushed ${image} image"
    done
}

create_ecs_cluster() {
    log_info "Creating ECS cluster..."

    CLUSTER_NAME="${STACK_NAME}-cluster"

    # Check if cluster exists
    if aws ecs describe-clusters --clusters "${CLUSTER_NAME}" \
        --region "${REGION}" | grep -q "${CLUSTER_NAME}"; then
        log_warn "Cluster already exists: ${CLUSTER_NAME}"
    else
        aws ecs create-cluster \
            --cluster-name "${CLUSTER_NAME}" \
            --region "${REGION}" \
            --tags key=Environment,value=${ENVIRONMENT} key=Project,value=LARS

        log_info "✅ ECS cluster created: ${CLUSTER_NAME}"
    fi
}

create_task_definitions() {
    log_info "Creating ECS task definitions..."

    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_URL="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
    local dd_agent_platform_env="" dd_agent_runtime_security_env="" dd_agent_extra_fields="" task_extra_fields=""

    if [ "${LAUNCH_TYPE}" = "FARGATE" ]; then
        dd_agent_platform_env='
        { "name": "ECS_FARGATE", "value": "true" },'
    else
        dd_agent_runtime_security_env='
        { "name": "DD_RUNTIME_SECURITY_CONFIG_ENABLED", "value": "true" },
        { "name": "DD_RUNTIME_SECURITY_CONFIG_REMOTE_CONFIGURATION_ENABLED", "value": "true" },'
        dd_agent_extra_fields=',
      "linuxParameters": {
        "capabilities": {
          "add": ["SYS_ADMIN", "SYS_RESOURCE", "SYS_PTRACE", "NET_ADMIN", "NET_BROADCAST", "NET_RAW", "IPC_LOCK", "CHOWN"]
        }
      },
      "mountPoints": [
        {
          "containerPath": "/sys/kernel/debug",
          "sourceVolume": "debug",
          "readOnly": false
        }
      ]'
        task_extra_fields=',
  "volumes": [
    {
      "host": {
        "sourcePath": "/sys/kernel/debug"
      },
      "name": "debug"
    }
  ]'
    fi

    # Orderer Task Definition
    cat > /tmp/orderer-task.json <<EOF
{
  "family": "${STACK_NAME}-orderer",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["${LAUNCH_TYPE}"],
  "cpu": "${TASK_CPU}",
  "memory": "${TASK_MEMORY}",
  "containerDefinitions": [
    {
      "name": "orderer",
      "image": "${ECR_URL}/${ECR_REPOSITORY}:orderer-${IMAGE_TAG}",
      "portMappings": [
        {
          "containerPort": 7050,
          "protocol": "tcp"
        }
      ],
      "environment": [
        {
          "name": "ORDERER_GENERAL_LOGLEVEL",
          "value": "INFO"
        },
        {
          "name": "ORDERER_GENERAL_LISTENADDRESS",
          "value": "0.0.0.0"
        },
        {
          "name": "DD_ENV",
          "value": "${DD_ENV}"
        },
        {
          "name": "DD_SERVICE",
          "value": "lars-blockchain-orderer"
        },
        {
          "name": "DD_VERSION",
          "value": "${DD_VERSION}"
        }
      ],
      "dependsOn": [
        {
          "containerName": "datadog-agent",
          "condition": "START"
        }
      ],
      "dockerLabels": {
        "com.datadoghq.tags.env": "${DD_ENV}",
        "com.datadoghq.tags.service": "lars-blockchain-orderer",
        "com.datadoghq.tags.version": "${DD_VERSION}",
        "com.datadoghq.tags.project": "lars-blockchain"
      },
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/${STACK_NAME}-orderer",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }
    },
    {
      "name": "datadog-agent",
      "image": "public.ecr.aws/datadog/agent:latest",
      "essential": true,
      "portMappings": [
        {
          "containerPort": 8126,
          "protocol": "tcp"
        },
        {
          "containerPort": 8125,
          "protocol": "udp"
        }
      ],
      "environment": [
${dd_agent_platform_env}${dd_agent_runtime_security_env}
        { "name": "DD_SITE", "value": "${DD_SITE}" },
        { "name": "DD_ENV", "value": "${DD_ENV}" },
        { "name": "DD_SERVICE", "value": "lars-blockchain-orderer" },
        { "name": "DD_VERSION", "value": "${DD_VERSION}" },
        { "name": "DD_APM_ENABLED", "value": "true" },
        { "name": "DD_LOGS_ENABLED", "value": "true" },
        { "name": "DD_LOGS_CONFIG_CONTAINER_COLLECT_ALL", "value": "true" },
        { "name": "DD_PROCESS_AGENT_ENABLED", "value": "true" },
        { "name": "DD_DOGSTATSD_NON_LOCAL_TRAFFIC", "value": "true" },
        { "name": "DD_CONTAINER_EXCLUDE", "value": "name:datadog-agent" }
      ],
      "secrets": [
        {
          "name": "DD_API_KEY",
          "valueFrom": "${DD_API_KEY_SECRET_ARN}"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/${STACK_NAME}-orderer-datadog-agent",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }${dd_agent_extra_fields}
    }
  ]${task_extra_fields}
}
EOF

    aws ecs register-task-definition \
        --cli-input-json file:///tmp/orderer-task.json \
        --region "${REGION}"

    # Peer Task Definition
    cat > /tmp/peer-task.json <<EOF
{
  "family": "${STACK_NAME}-peer",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["${LAUNCH_TYPE}"],
  "cpu": "${TASK_CPU}",
  "memory": "${TASK_MEMORY}",
  "containerDefinitions": [
    {
      "name": "peer",
      "image": "${ECR_URL}/${ECR_REPOSITORY}:peer-${IMAGE_TAG}",
      "portMappings": [
        {
          "containerPort": 7051,
          "protocol": "tcp"
        },
        {
          "containerPort": 7052,
          "protocol": "tcp"
        }
      ],
      "environment": [
        {
          "name": "CORE_PEER_LOCALMSPID",
          "value": "Org1MSP"
        },
        {
          "name": "DD_ENV",
          "value": "${DD_ENV}"
        },
        {
          "name": "DD_SERVICE",
          "value": "lars-blockchain-peer"
        },
        {
          "name": "DD_VERSION",
          "value": "${DD_VERSION}"
        }
      ],
      "dependsOn": [
        {
          "containerName": "datadog-agent",
          "condition": "START"
        }
      ],
      "dockerLabels": {
        "com.datadoghq.tags.env": "${DD_ENV}",
        "com.datadoghq.tags.service": "lars-blockchain-peer",
        "com.datadoghq.tags.version": "${DD_VERSION}",
        "com.datadoghq.tags.project": "lars-blockchain"
      },
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/${STACK_NAME}-peer",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }
    },
    {
      "name": "datadog-agent",
      "image": "public.ecr.aws/datadog/agent:latest",
      "essential": true,
      "portMappings": [
        {
          "containerPort": 8126,
          "protocol": "tcp"
        },
        {
          "containerPort": 8125,
          "protocol": "udp"
        }
      ],
      "environment": [
${dd_agent_platform_env}${dd_agent_runtime_security_env}
        { "name": "DD_SITE", "value": "${DD_SITE}" },
        { "name": "DD_ENV", "value": "${DD_ENV}" },
        { "name": "DD_SERVICE", "value": "lars-blockchain-peer" },
        { "name": "DD_VERSION", "value": "${DD_VERSION}" },
        { "name": "DD_APM_ENABLED", "value": "true" },
        { "name": "DD_LOGS_ENABLED", "value": "true" },
        { "name": "DD_LOGS_CONFIG_CONTAINER_COLLECT_ALL", "value": "true" },
        { "name": "DD_PROCESS_AGENT_ENABLED", "value": "true" },
        { "name": "DD_DOGSTATSD_NON_LOCAL_TRAFFIC", "value": "true" },
        { "name": "DD_CONTAINER_EXCLUDE", "value": "name:datadog-agent" }
      ],
      "secrets": [
        {
          "name": "DD_API_KEY",
          "valueFrom": "${DD_API_KEY_SECRET_ARN}"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/${STACK_NAME}-peer-datadog-agent",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }${dd_agent_extra_fields}
    }
  ]${task_extra_fields}
}
EOF

    aws ecs register-task-definition \
        --cli-input-json file:///tmp/peer-task.json \
        --region "${REGION}"

    log_info "✅ Task definitions created"
}

create_ecs_services() {
    log_info "Creating ECS services..."

    CLUSTER_NAME="${STACK_NAME}-cluster"

    resolve_private_network_configuration

    # Create Orderer Service
    aws ecs create-service \
        --cluster "${CLUSTER_NAME}" \
        --service-name "${STACK_NAME}-orderer-service" \
        --task-definition "${STACK_NAME}-orderer" \
        --desired-count 1 \
        --launch-type "${LAUNCH_TYPE}" \
        --network-configuration "${ECS_NETWORK_CONFIGURATION}" \
        --region "${REGION}" || log_warn "Orderer service may already exist"

    # Create Peer Service
    aws ecs create-service \
        --cluster "${CLUSTER_NAME}" \
        --service-name "${STACK_NAME}-peer-service" \
        --task-definition "${STACK_NAME}-peer" \
        --desired-count 1 \
        --launch-type "${LAUNCH_TYPE}" \
        --network-configuration "${ECS_NETWORK_CONFIGURATION}" \
        --region "${REGION}" || log_warn "Peer service may already exist"

    log_info "✅ ECS services created"
}

deploy_rest_api() {
    log_info "Deploying REST API..."

    # Build and push REST API Docker image
    docker build -f /Users/larsinc./Documents/LARS/lars-cloud/Dockerfile \
        -t "${ECR_REPOSITORY}:api-${IMAGE_TAG}" \
        /Users/larsinc./Documents/LARS/lars-cloud

    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_URL="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"

    local api_image_uri="${ECR_URL}/${ECR_REPOSITORY}:api-${IMAGE_TAG}"
    docker tag "${ECR_REPOSITORY}:api-${IMAGE_TAG}" "${api_image_uri}"
    docker push "${api_image_uri}"

    log_info "✅ REST API deployed"
}

verify_deployment() {
    log_info "Verifying deployment..."

    CLUSTER_NAME="${STACK_NAME}-cluster"

    # Check cluster status
    CLUSTER_STATUS=$(aws ecs describe-clusters \
        --clusters "${CLUSTER_NAME}" \
        --region "${REGION}" \
        --query "clusters[0].status" \
        --output text)

    if [ "${CLUSTER_STATUS}" = "ACTIVE" ]; then
        log_info "✅ Cluster is active"
    else
        log_warn "Cluster status: ${CLUSTER_STATUS}"
    fi

    # Check services
    aws ecs list-services \
        --cluster "${CLUSTER_NAME}" \
        --region "${REGION}" \
        --query "serviceArns" \
        --output table

    log_info "✅ Deployment verified"
}

# ─────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────

main() {
    log_info "Starting LARS Blockchain ECS Deployment..."
    log_info "Region: ${REGION}, Environment: ${ENVIRONMENT}"

    check_prerequisites
    build_docker_image
    push_to_ecr
    create_ecs_cluster
    create_log_groups
    create_task_definitions
    create_ecs_services
    deploy_rest_api
    verify_deployment

    log_info ""
    log_info "═══════════════════════════════════════════════════════════"
    log_info "✅ Deployment completed successfully!"
    log_info "═══════════════════════════════════════════════════════════"
    log_info ""
    log_info "Next steps:"
    log_info "1. Monitor ECS services: aws ecs list-services --cluster ${STACK_NAME}-cluster"
    log_info "2. Check logs: aws logs tail /ecs/${STACK_NAME}-orderer --follow"
    log_info "3. Test API: curl https://api.lars-technologies.com/blockchain/health"
    log_info ""
}

main "$@"
