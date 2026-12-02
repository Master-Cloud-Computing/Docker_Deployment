#!/bin/bash
set -e

# ==========================================
# 0. PARÁMETROS (jdf / us-east-1)
# ==========================================
INICIALES="jdf"
REGION="us-east-1"
REPO_NAME="jdf-webcorp-app"
IMAGE_TAG="v1"
CLUSTER_NAME="jdf-ClusterWebCorp"
SERVICE_NAME="jdf-ServeiWebContenidors"
TASK_FAMILY="jdf-task-webcorp"
IMAGEN_BASE="jesus_fajardo:1.1"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_URI="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com/${REPO_NAME}:${IMAGE_TAG}"

echo "=========================================="
echo " 3.1. ADAPTANDO APP-CONTACTES (SIN ROOT) Y SUBIENDO A ECR"
echo "=========================================="
mkdir -p ~/webcorp-build
cat <<DOCKERFILE > ~/webcorp-build/Dockerfile
FROM ${IMAGEN_BASE}
RUN sed -i 's/80/8080/g' /etc/apache2/sites-available/000-default.conf /etc/apache2/ports.conf && \
    chown -R www-data:www-data /var/www/html /var/log/apache2 /var/run/apache2
USER www-data
EXPOSE 8080
DOCKERFILE

docker build -t ${REPO_NAME}:${IMAGE_TAG} ~/webcorp-build

aws ecr create-repository --repository-name ${REPO_NAME} --region ${REGION}
aws ecr get-login-password --region ${REGION} | docker login --username AWS --password-stdin ${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com

docker tag ${REPO_NAME}:${IMAGE_TAG} ${ECR_URI}
docker push ${ECR_URI}

echo "=========================================="
echo " 3.2. GENERANDO JSON Y REGISTRANDO TAREA"
echo "=========================================="
cat <<JSON > task-definition.json
{
  "family": "${TASK_FAMILY}",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "256",
  "memory": "512",
  "executionRoleArn": "arn:aws:iam::${ACCOUNT_ID}:role/LabRole",
  "containerDefinitions": [
    {
      "name": "${REPO_NAME}-container",
      "image": "${ECR_URI}",
      "essential": true,
      "user": "www-data",
      "portMappings": [
        {
          "containerPort": 8080,
          "protocol": "tcp"
        }
      ],
      "environment": [
        { "name": "APP_ENV", "value": "production" },
        { "name": "DB_HOST", "value": "db.corp.local" }
      ]
    }
  ]
}
JSON

aws ecs register-task-definition --cli-input-json file://task-definition.json --region ${REGION}

echo "=========================================="
echo " 3.3. CREANDO CLÚSTER Y SERVICIO (2 NODOS)"
echo "=========================================="
SUBNET_ID=$(aws ec2 describe-subnets --filters "Name=availability-zone,Values=us-east-1a" --query "Subnets[0].SubnetId" --output text --region ${REGION})
VPC_ID=$(aws ec2 describe-subnets --subnet-ids ${SUBNET_ID} --query "Subnets[0].VpcId" --output text --region ${REGION})

SG_NAME="jdf-sg-webcorp"
SG_ID=$(aws ec2 create-security-group --group-name ${SG_NAME} --description "SG WebCorp ECS" --vpc-id ${VPC_ID} --query "GroupId" --output text --region ${REGION} 2>/dev/null || aws ec2 describe-security-groups --filters "Name=group-name,Values=${SG_NAME}" --query "SecurityGroups[0].GroupId" --output text --region ${REGION})

for PORT in 22 80 443 8080; do
  aws ec2 authorize-security-group-ingress --group-id ${SG_ID} --protocol tcp --port ${PORT} --cidr 0.0.0.0/0 --region ${REGION} 2>/dev/null || true
done

aws ecs create-cluster --cluster-name ${CLUSTER_NAME} --region ${REGION}

aws ecs create-service \
    --cluster ${CLUSTER_NAME} \
    --service-name ${SERVICE_NAME} \
    --task-definition ${TASK_FAMILY} \
    --desired-count 2 \
    --launch-type FARGATE \
    --network-configuration "awsvpcConfiguration={subnets=[${SUBNET_ID}],securityGroups=[${SG_ID}],assignPublicIp=ENABLED}" \
    --region ${REGION}

echo "=========================================="
echo " 3.4. MONITORIZACIÓN Y VALIDACIÓN FINAL"
echo "=========================================="
echo "Esperando a que las 2 réplicas pasen a estado RUNNING (tarda ~1-2 minutos)..."
aws ecs wait services-stable --cluster ${CLUSTER_NAME} --services ${SERVICE_NAME} --region ${REGION}

echo "--- Estado del Servicio ---"
aws ecs describe-services --cluster ${CLUSTER_NAME} --services ${SERVICE_NAME} --query "services[0].{Servicio:serviceName,Estado:status,Deseadas:desiredCount,Ejecutando:runningCount}" --output table --region ${REGION}

TASK_ARNS=$(aws ecs list-tasks --cluster ${CLUSTER_NAME} --query "taskArns" --output text --region ${REGION})
ENI_IDS=$(aws ecs describe-tasks --cluster ${CLUSTER_NAME} --tasks ${TASK_ARNS} --query "tasks[*].attachments[0].details[?name=='networkInterfaceId'].value" --output text --region ${REGION})

echo "--- IPs Públicas de las 2 réplicas (Accede por http://<IP>:8080) ---"
aws ec2 describe-network-interfaces --network-interface-ids ${ENI_IDS} --query "NetworkInterfaces[*].Association.PublicIp" --output table --region ${REGION}
