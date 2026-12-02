# Automatización de Despliegue en AWS ECS Fargate (jdf)

Scripts en Bash utilizando AWS CLI para automatizar el ciclo de vida completo de un servicio web contenedorizado en Amazon ECS Fargate:
- Creación de repositorio privado en Amazon ECR y subida de imagen Docker sin privilegios `root` (`www-data`, puerto `8080`).
- Generación dinámica de `task-definition.json` (256 CPU, 512 MB RAM, variables de entorno `APP_ENV` y `DB_HOST`).
- Creación de clúster (`jdf-ClusterWebCorp`), grupo de seguridad y servicio orquestado con 2 réplicas (`jdf-ServeiWebContenidors`).
- Script de limpieza (`limpiar_ecs.sh`) para eliminar todos los recursos creados.
