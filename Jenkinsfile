pipeline {
    agent any


    parameters {
        booleanParam(
            name: 'DEPLOY_TO_ECS',
            defaultValue: true,
            description: 'Deploy ShopSphere API Gateway to AWS ECS'
        )
    }

    triggers {
        pollSCM('H/5 * * * *')
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 30, unit: 'MINUTES')
    }

    environment {
        CI_DB_PASSWORD = 'ci_only_password'
        DB_HOST = 'shopsphere-ci-db'
        DB_PORT = '5432'
        DB_USER = 'shopsphere'
        DB_PASSWORD = 'ci_only_password'
        JWT_SECRET = 'shopsphere_ci_test_secret_only'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                echo 'ShopSphere source code checked out.'
            }
        }

        stage('Start Test Database') {
            steps {
                sh '''
                    set -eu

                    docker rm -f shopsphere-ci-db >/dev/null 2>&1 || true

                    docker run -d \
                        --name shopsphere-ci-db \
                        --network jenkins_default \
                        --network-alias shopsphere-ci-db \
                        --health-cmd "pg_isready -U shopsphere -d shopsphere_auth_test" \
                        --health-interval 2s \
                        --health-timeout 3s \
                        --health-retries 30 \
                        -e POSTGRES_USER=shopsphere \
                        -e POSTGRES_PASSWORD="$CI_DB_PASSWORD" \
                        -e POSTGRES_DB=shopsphere_auth_test \
                        postgres:16-alpine

                    echo "Waiting for PostgreSQL initialization to finish..."

                    for attempt in $(seq 1 60); do
                        if docker logs shopsphere-ci-db 2>&1 | \
                            grep -qF "PostgreSQL init process complete; ready for start up."; then
                            break
                        fi

                        sleep 1
                    done

                    if ! docker logs shopsphere-ci-db 2>&1 | \
                        grep -qF "PostgreSQL init process complete; ready for start up."; then
                        echo "PostgreSQL initialization did not complete."
                        docker logs shopsphere-ci-db
                        exit 1
                    fi

                    echo "PostgreSQL initialization completed."

                    for attempt in $(seq 1 30); do
                        if docker exec shopsphere-ci-db \
                            pg_isready -U shopsphere -d shopsphere_auth_test; then
                            break
                        fi

                        sleep 2
                    done

                    docker exec shopsphere-ci-db \
                        pg_isready -U shopsphere -d shopsphere_auth_test

                    echo "Creating additional test databases..."

                    docker exec shopsphere-ci-db \
                        createdb -U shopsphere shopsphere_orders_test

                    docker exec shopsphere-ci-db \
                        createdb -U shopsphere shopsphere_products_test

                    docker exec shopsphere-ci-db \
                        createdb -U shopsphere shopsphere_payments_test

                    echo "All CI test databases are ready."
                '''
            }
        }

        stage('Test Auth Service') {
            steps {
                withEnv(['DB_NAME=shopsphere_auth_test']) {
                    dir('services/auth-service') {
                        sh 'npm ci'
                        sh 'npm test'
                    }
                }
            }
        }

        stage('Test Product Service') {
            steps {
                withEnv(['DB_NAME=shopsphere_products_test']) {
                    dir('services/product-service') {
                        sh 'npm ci'
                        sh 'npm test'
                    }
                }
            }
        }

        stage('Test Order Service') {
            steps {
                withEnv(['DB_NAME=shopsphere_orders_test']) {
                    dir('services/order-service') {
                        sh 'npm ci'
                        sh 'npm test'
                    }
                }
            }
        }

        stage('Test Payment Service') {
            steps {
                withEnv(['DB_NAME=shopsphere_payments_test']) {
                    dir('services/payment-service') {
                        sh 'npm ci'
                        sh 'npm test'
                    }
                }
            }
        }

        stage('API Gateway') {
            steps {
                dir('services/api-gateway') {
                    sh 'npm ci'
                    sh 'npm test'
                }
            }
        }



        stage('Build Docker Images') {
            steps {
                script {
                    def imageTag = sh(
                        script: 'echo "$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"',
                        returnStdout: true
                    ).trim()

                    echo "Building Docker images with tag: ${imageTag}"

                    sh """
                        set -eu

                        docker build -t shopsphere-api-gateway:${imageTag} services/api-gateway
                        docker build -t shopsphere-auth-service:${imageTag} services/auth-service
                        docker build -t shopsphere-product-service:${imageTag} services/product-service
                        docker build -t shopsphere-order-service:${imageTag} services/order-service
                        docker build -t shopsphere-payment-service:${imageTag} services/payment-service

                        echo "All five Docker images built successfully."
                    """
                }
            }
        }

        stage('Trivy Security Scan') {
            steps {
                script {
                    def imageTag = sh(
                        script: 'echo "$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"',
                        returnStdout: true
                    ).trim()

                    echo "Scanning Docker images tagged: ${imageTag}"

                    sh """
                        set -eu

                        trivy image \
                            --scanners vuln \
                            --severity HIGH,CRITICAL \
                            --exit-code 1 \
                            --no-progress \
                            shopsphere-api-gateway:${imageTag}

                        trivy image \
                            --scanners vuln \
                            --severity HIGH,CRITICAL \
                            --exit-code 1 \
                            --no-progress \
                            shopsphere-auth-service:${imageTag}

                        trivy image \
                            --scanners vuln \
                            --severity HIGH,CRITICAL \
                            --exit-code 1 \
                            --no-progress \
                            shopsphere-product-service:${imageTag}

                        trivy image \
                            --scanners vuln \
                            --severity HIGH,CRITICAL \
                            --exit-code 1 \
                            --no-progress \
                            shopsphere-order-service:${imageTag}

                        trivy image \
                            --scanners vuln \
                            --severity HIGH,CRITICAL \
                            --exit-code 1 \
                            --no-progress \
                            shopsphere-payment-service:${imageTag}

                        echo "All five Docker images passed Trivy security scanning."
                    """
                }
            }
        }

        stage('Push Images to AWS ECR') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecr-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu

                        export AWS_DEFAULT_REGION=ap-south-1

                        ACCOUNT_ID=727876783162
                        REGISTRY="${ACCOUNT_ID}.dkr.ecr.ap-south-1.amazonaws.com"
                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"

                        echo "Pushing images with unique tag: ${IMAGE_TAG}"

                        echo "Authenticating with AWS ECR..."

                        aws ecr get-login-password --region ap-south-1 |
                            docker login --username AWS --password-stdin "$REGISTRY"

                        SERVICES="
                        api-gateway
                        auth-service
                        product-service
                        order-service
                        payment-service
                        "

                        for SERVICE in $SERVICES; do
                            IMAGE="shopsphere-${SERVICE}"
                            ECR_IMAGE="${REGISTRY}/${IMAGE}:${IMAGE_TAG}"

                            echo "Pushing ${ECR_IMAGE}..."

                            docker tag "${IMAGE}:${IMAGE_TAG}" "$ECR_IMAGE"
                            docker push "$ECR_IMAGE"
                        done

                        echo "All five images pushed successfully to AWS ECR."

                        docker logout "$REGISTRY"
                    '''
                }
            }
        }

        stage('Verify ECS Deployment Access') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu

                        export AWS_DEFAULT_REGION=ap-south-1

                        echo "Verifying ECS deployment identity..."

                        aws sts get-caller-identity \
                            --query Arn \
                            --output text

                        echo "Checking ECS task definition read access..."

                        aws ecs describe-task-definition \
                            --task-definition shopsphere-api-gateway \
                            --query 'taskDefinition.{Family:family,Revision:revision,Containers:containerDefinitions[*].name}' \
                            --output json

                        echo "ECS deployment credentials verified."
                    '''
                }
            }
        }

        stage('Deploy Auth Service to ECS') {
            when {
                expression { params.DEPLOY_TO_ECS == true }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION=ap-south-1

                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"
                        IMAGE_URI="727876783162.dkr.ecr.ap-south-1.amazonaws.com/shopsphere-auth-service:${IMAGE_TAG}"

                        ./scripts/deploy-ecs-service.sh \
                            shopsphere-auth-service \
                            shopsphere-auth-service \
                            auth-service \
                            "$IMAGE_URI"
                    '''
                }
            }
        }

        stage('Deploy Product Service to ECS') {
            when {
                expression { params.DEPLOY_TO_ECS == true }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION=ap-south-1

                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"
                        IMAGE_URI="727876783162.dkr.ecr.ap-south-1.amazonaws.com/shopsphere-product-service:${IMAGE_TAG}"

                        ./scripts/deploy-ecs-service.sh \
                            shopsphere-product-service \
                            shopsphere-product-service \
                            product-service \
                            "$IMAGE_URI"
                    '''
                }
            }
        }

        stage('Deploy Order Service to ECS') {
            when {
                expression { params.DEPLOY_TO_ECS == true }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION=ap-south-1

                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"
                        IMAGE_URI="727876783162.dkr.ecr.ap-south-1.amazonaws.com/shopsphere-order-service:${IMAGE_TAG}"

                        ./scripts/deploy-ecs-service.sh \
                            shopsphere-order-service \
                            shopsphere-order-service \
                            order-service \
                            "$IMAGE_URI"
                    '''
                }
            }
        }

        stage('Deploy Payment Service to ECS') {
            when {
                expression { params.DEPLOY_TO_ECS == true }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION=ap-south-1

                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"
                        IMAGE_URI="727876783162.dkr.ecr.ap-south-1.amazonaws.com/shopsphere-payment-service:${IMAGE_TAG}"

                        ./scripts/deploy-ecs-service.sh \
                            shopsphere-payment-service \
                            shopsphere-payment-service \
                            payment-service \
                            "$IMAGE_URI"
                    '''
                }
            }
        }

        stage('Deploy API Gateway to ECS') {
            when {
                expression {
                    params.DEPLOY_TO_ECS == true
                }
            }
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecs-jenkins',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION=ap-south-1

                        ACCOUNT_ID=727876783162
                        IMAGE_TAG="$(git rev-parse --short=12 HEAD)-${BUILD_NUMBER}"
                        IMAGE_URI="${ACCOUNT_ID}.dkr.ecr.ap-south-1.amazonaws.com/shopsphere-api-gateway:${IMAGE_TAG}"

                        ./scripts/deploy-ecs-service.sh \
                            shopsphere-api-gateway \
                            shopsphere-api-gateway \
                            api-gateway \
                            "$IMAGE_URI"

                        TARGET_GROUP_ARN="arn:aws:elasticloadbalancing:ap-south-1:727876783162:targetgroup/shopsphere-gateway-tg/d3792d9955d3bdef"

                        echo "Checking ALB target health..."

                        ALB_HEALTHY_TARGETS=0

                        for ATTEMPT in $(seq 1 12); do
                            ALB_HEALTHY_TARGETS="$(aws elbv2 describe-target-health \
                                --target-group-arn "$TARGET_GROUP_ARN" \
                                --region ap-south-1 \
                                --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' \
                                --output text)"

                            echo "Healthy ALB targets: ${ALB_HEALTHY_TARGETS}"

                            if [ "$ALB_HEALTHY_TARGETS" -ge 1 ]; then
                                echo "ALB target health check PASSED."
                                break
                            fi

                            if [ "$ATTEMPT" -eq 12 ]; then
                                echo "ERROR: No healthy ALB targets."
                                exit 1
                            fi

                            sleep 10
                        done

                        HEALTH_URL="http://shopsphere-alb-2103338377.ap-south-1.elb.amazonaws.com/health"

                        echo "Checking API Gateway HTTP health..."

                        for ATTEMPT in $(seq 1 12); do
                            if RESPONSE="$(curl --fail --silent --show-error "$HEALTH_URL")" &&
                            echo "$RESPONSE" | jq -e '.success == true and .service == "api-gateway" and .status == "healthy"' >/dev/null; then

                                echo "API Gateway HTTP health check PASSED."
                                echo "Response: $RESPONSE"
                                break
                            fi

                            if [ "$ATTEMPT" -eq 12 ]; then
                                echo "ERROR: API Gateway health check failed."
                                exit 1
                            fi

                            sleep 10
                        done
                    '''
                }
            }
        }
    }

    post {
        always {
            echo 'Cleaning up temporary CI database...'

            sh '''
                docker rm -f shopsphere-ci-db >/dev/null 2>&1 || true
            '''
        }

        success {
            echo 'ShopSphere CI tests completed successfully!'
        }

        failure {
            echo 'ShopSphere CI pipeline failed. Check the stage logs.'
        }
    }
}
