#!/usr/bin/env bash

set -Eeuo pipefail

# --------------------------------------------------
# ShopSphere ECS Deployment Script
# --------------------------------------------------

AWS_REGION="${AWS_REGION:-ap-south-1}"
ECS_CLUSTER="${ECS_CLUSTER:-shopsphere-cluster}"

TASK_FAMILY="${1:?Usage: deploy-ecs-service.sh <task-family> <service-name> <container-name> <image-uri>}"

ECS_SERVICE="${2:?Missing ECS service name}"
CONTAINER_NAME="${3:?Missing container name}"
IMAGE_URI="${4:?Missing image URI}"

# --------------------------------------------------
# Validate inputs
# --------------------------------------------------

if [[ ! "$TASK_FAMILY" =~ ^shopsphere-[a-z0-9-]+$ ]]; then
    echo "ERROR: Invalid ShopSphere task family."
    exit 1
fi

if [[ ! "$ECS_SERVICE" =~ ^shopsphere-[a-z0-9-]+$ ]]; then
    echo "ERROR: Invalid ShopSphere ECS service."
    exit 1
fi

if [[ ! "$IMAGE_URI" =~ ^727876783162\.dkr\.ecr\.ap-south-1\.amazonaws\.com/shopsphere-[a-z0-9-]+:[a-f0-9]{12}-[0-9]+$ ]]; then
    echo "ERROR: Image URI must use a ShopSphere ECR repository and a 12-character Git SHA followed by a Jenkins build number."
    exit 1
fi

# --------------------------------------------------
# Validate service-to-container mapping
# --------------------------------------------------

case "${TASK_FAMILY}|${ECS_SERVICE}|${CONTAINER_NAME}" in
    "shopsphere-api-gateway|shopsphere-api-gateway|api-gateway")
        EXPECTED_REPOSITORY="shopsphere-api-gateway"
        HEALTH_CHECK_PORT=5000
        ;;
    "shopsphere-auth-service|shopsphere-auth-service|auth-service")
        EXPECTED_REPOSITORY="shopsphere-auth-service"
        HEALTH_CHECK_PORT=5001
        ;;
    "shopsphere-product-service|shopsphere-product-service|product-service")
        EXPECTED_REPOSITORY="shopsphere-product-service"
        HEALTH_CHECK_PORT=5002
        ;;
    "shopsphere-order-service|shopsphere-order-service|order-service")
        EXPECTED_REPOSITORY="shopsphere-order-service"
        HEALTH_CHECK_PORT=5003
        ;;
    "shopsphere-payment-service|shopsphere-payment-service|payment-service")
        EXPECTED_REPOSITORY="shopsphere-payment-service"
        HEALTH_CHECK_PORT=5004
        ;;
    *)
        echo "ERROR: Invalid ShopSphere deployment combination."
        exit 1
        ;;
esac

if [[ "$IMAGE_URI" != *"/${EXPECTED_REPOSITORY}:"* ]]; then
    echo "ERROR: Image repository does not match the selected service."
    exit 1
fi


TEMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TEMP_DIR"
}


trap cleanup EXIT

CURRENT_TASK_DEF="$TEMP_DIR/current-task-definition.json"
NEW_TASK_DEF="$TEMP_DIR/new-task-definition.json"

HEALTH_CHECK_COMMAND="require('http').get('http://127.0.0.1:${HEALTH_CHECK_PORT}/health', (res) => { res.resume(); process.exit(res.statusCode === 200 ? 0 : 1); }).on('error', () => process.exit(1));"

# --------------------------------------------------
# Retrieve existing task definition
# --------------------------------------------------

echo "Retrieving current task definition: $TASK_FAMILY"

aws ecs describe-task-definition \
    --task-definition "$TASK_FAMILY" \
    --region "$AWS_REGION" \
    --output json > "$CURRENT_TASK_DEF"

# --------------------------------------------------
# Update only the selected container image
# --------------------------------------------------

jq \
    --arg container "$CONTAINER_NAME" \
    --arg image "$IMAGE_URI" \
    --arg health_command "$HEALTH_CHECK_COMMAND" \
    '
    .taskDefinition
    | del(
        .taskDefinitionArn,
        .revision,
        .status,
        .requiresAttributes,
        .compatibilities,
        .registeredAt,
        .registeredBy,
        .deregisteredAt
      )
    | if ([.containerDefinitions[] | select(.name == $container)] | length) != 1
      then error("Expected exactly one matching container")
      else
        .containerDefinitions |= map(
          if .name == $container
          then
            .image = $image
            | .healthCheck = {
                command: ["CMD", "node", "-e", $health_command],
                interval: 30,
                timeout: 5,
                retries: 3,
                startPeriod: 10
              }
          else .
          end
        )
      end
    ' "$CURRENT_TASK_DEF" > "$NEW_TASK_DEF"

# --------------------------------------------------
# Register new task definition revision
# --------------------------------------------------

echo "Registering new task definition revision..."

NEW_TASK_DEF_ARN="$(
    aws ecs register-task-definition \
        --cli-input-json "file://$NEW_TASK_DEF" \
        --region "$AWS_REGION" \
        --query 'taskDefinition.taskDefinitionArn' \
        --output text
)"

echo "Registered: $NEW_TASK_DEF_ARN"

# --------------------------------------------------
# Update ECS service
# --------------------------------------------------

echo "Updating ECS service: $ECS_SERVICE"

aws ecs update-service \
    --cluster "$ECS_CLUSTER" \
    --service "$ECS_SERVICE" \
    --task-definition "$NEW_TASK_DEF_ARN" \
    --region "$AWS_REGION" \
    --query 'service.{Name:serviceName,Status:status,TaskDefinition:taskDefinition}' \
    --output json

# --------------------------------------------------
# Wait for stable deployment
# --------------------------------------------------

echo "Waiting for ECS service to become stable..."

if aws ecs wait services-stable \
    --cluster "$ECS_CLUSTER" \
    --services "$ECS_SERVICE" \
    --region "$AWS_REGION"; then

    echo "ECS service deployment completed successfully."

else

    echo "ERROR: ECS deployment failed or timed out."
    echo "Collecting ECS deployment diagnostics..."

    aws ecs describe-services \
        --cluster "$ECS_CLUSTER" \
        --services "$ECS_SERVICE" \
        --region "$AWS_REGION" \
        --query 'services[0].{
            Service:serviceName,
            Status:status,
            TaskDefinition:taskDefinition,
            Deployments:deployments[].{
                Status:status,
                RolloutState:rolloutState,
                Reason:rolloutStateReason,
                TaskDefinition:taskDefinition
            },
            RecentEvents:events[0:10].[createdAt,message]
        }' \
        --output json || true

    echo "Check ECS service events and CloudWatch logs."
    exit 1
fi

echo "Task definition: $NEW_TASK_DEF_ARN"