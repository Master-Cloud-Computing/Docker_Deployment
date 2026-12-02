#!/bin/bash
echo "=========================================="
echo " LIMPIANDO RECURSOS DE AWS ECS Y ECR (jdf)"
echo "=========================================="

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

echo "1. Deteniendo y eliminando el servicio..."
aws ecs update-service --cluster jdf-ClusterWebCorp --service jdf-ServeiWebContenidors --desired-count 0 --region us-east-1 >/dev/null 2>&1 || true
aws ecs delete-service --cluster jdf-ClusterWebCorp --service jdf-ServeiWebContenidors --force --region us-east-1 >/dev/null 2>&1 || true

echo "Esperando 15 segundos a que se liberen las tareas..."
sleep 15

echo "2. Eliminando el clúster..."
aws ecs delete-cluster --cluster jdf-ClusterWebCorp --region us-east-1 >/dev/null 2>&1 || true

echo "3. Anulando registro de las definiciones de tarea..."
for REV in 1 2 3 4 5; do
  aws ecs deregister-task-definition --task-definition jdf-task-webcorp:${REV} --region us-east-1 >/dev/null 2>&1 || true
done

echo "4. Eliminando repositorio ECR y sus imágenes..."
aws ecr delete-repository --repository-name jdf-webcorp-app --force --region us-east-1 >/dev/null 2>&1 || true

echo "5. Limpiando imágenes Docker y archivos temporales locales..."
docker rmi -f jdf-webcorp-app:v1 ${ACCOUNT_ID}.dkr.ecr.us-east-1.amazonaws.com/jdf-webcorp-app:v1 >/dev/null 2>&1 || true
rm -rf ~/webcorp-build task-definition.json

echo "=========================================="
echo " LIMPIEZA COMPLETADA"
echo "=========================================="
