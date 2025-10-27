# 🚀 Inicio Rápido

Esta guía te ayudará a desplegar la arquitectura AWS en menos de 10 minutos.

## Prerrequisitos

✅ Terraform >= 1.0 instalado  
✅ AWS CLI configurado con credenciales  
✅ Node.js >= 16 instalado  
✅ Permisos de AWS para crear recursos  

## Paso 1: Configurar Variables

```bash
# Copiar archivo de ejemplo
cd environments/dev
cp terraform.tfvars.example terraform.tfvars

# Editar con tus valores (opcional - los valores por defecto funcionan)
# vim terraform.tfvars
```

## Paso 2: Configurar Contraseña de RDS

```bash
# Opción recomendada: Variable de entorno
export TF_VAR_rds_master_password="TuPasswordSegura123!"

# Verificar
echo $TF_VAR_rds_master_password
```

## Paso 3: Desplegar Infraestructura

```bash
# Desde la raíz del proyecto
./scripts/deploy.sh dev
```

El script hará automáticamente:
- ✅ Instalar dependencias de Lambda
- ✅ Inicializar Terraform
- ✅ Validar configuración
- ✅ Generar plan de despliegue
- ✅ Aplicar cambios (después de confirmación)

## Paso 4: Verificar Despliegue

```bash
# Ver outputs
cd environments/dev
terraform output

# O usar el script de prueba
./scripts/test-flow.sh dev
```

## Paso 5: Probar la Arquitectura

```bash
# Enviar evento de prueba
aws events put-events \
    --entries '[{
        "Source": "custom.rds.processor",
        "DetailType": "RDS Event Processed",
        "Detail": "{\"test\": \"data\"}"
    }]'

# Ver logs en tiempo real
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --follow
```

## Recursos Creados

Después del despliegue tendrás:

- 🌐 **VPC** con subnets públicas y privadas
- 🔐 **Security Groups** para Lambda y RDS
- 🚪 **VPC Endpoints** para S3 y DynamoDB
- 🗄️ **RDS PostgreSQL** (db.t3.micro)
- ⚡ **3 Funciones Lambda**
- 📬 **SQS Queue** con Dead Letter Queue
- 🗃️ **DynamoDB Table** con PITR
- 🪣 **S3 Bucket** con versionado
- 🔔 **EventBridge Rules** (2 reglas)
- 📊 **CloudWatch Logs** para todas las funciones

## Verificar que Todo Funciona

### 1. Verificar Lambda Functions
```bash
aws lambda list-functions \
  --query 'Functions[?starts_with(FunctionName, `aws-architecture-dev`)].FunctionName'
```

### 2. Verificar SQS
```bash
aws sqs list-queues \
  --query 'QueueUrls[?contains(@, `aws-architecture-dev`)]'
```

### 3. Verificar DynamoDB
```bash
aws dynamodb list-tables \
  --query 'TableNames[?contains(@, `aws-architecture-dev`)]'
```

### 4. Verificar S3
```bash
aws s3 ls | grep aws-architecture-dev
```

### 5. Ver Logs de Lambda
```bash
# Lambda 1: RDS Event Processor
aws logs tail /aws/lambda/aws-architecture-dev-rds-processor --follow

# Lambda 2: EventBridge Router
aws logs tail /aws/lambda/aws-architecture-dev-eventbridge-router --follow

# Lambda 3: SQS Processor
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --follow
```

## Flujo de Prueba Completo

```bash
# 1. Enviar evento a EventBridge
aws events put-events \
    --entries '[{
        "Source": "custom.rds.processor",
        "DetailType": "RDS Event Processed",
        "Detail": "{\"test\": \"Hello from EventBridge\", \"timestamp\": \"'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'\"}"
    }]'

# 2. Esperar 10 segundos
sleep 10

# 3. Verificar datos en DynamoDB
aws dynamodb scan \
    --table-name aws-architecture-dev-table \
    --limit 5

# 4. Verificar archivos en S3
aws s3 ls s3://aws-architecture-dev-data-bucket/processed/ --recursive

# 5. Ver métricas en CloudWatch
open "https://console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:"
```

## Troubleshooting Común

### Lambda en VPC no puede acceder a internet
```bash
# Verificar NAT Gateway
aws ec2 describe-nat-gateways \
  --filter "Name=tag:Environment,Values=dev"

# Verificar rutas
aws ec2 describe-route-tables \
  --filters "Name=tag:Environment,Values=dev"
```

### RDS no genera eventos
```bash
# Verificar reglas de EventBridge
aws events list-rules \
  --name-prefix aws-architecture-dev

# Verificar targets
aws events list-targets-by-rule \
  --rule aws-architecture-dev-rds-events
```

### SQS no recibe mensajes
```bash
# Verificar política de la cola
aws sqs get-queue-attributes \
  --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text) \
  --attribute-names Policy

# Ver mensajes en la cola
aws sqs receive-message \
  --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text) \
  --max-number-of-messages 10
```

### Lambda timeout
```bash
# Aumentar timeout en variables
# Edit: environments/dev/main.tf
# Cambiar: timeout = 300  # 5 minutos

# Re-aplicar
terraform apply
```

## Limpieza

Cuando termines de probar:

```bash
# Opción 1: Usar script
./scripts/destroy.sh dev

# Opción 2: Manual
cd environments/dev
terraform destroy
```

⚠️ **ADVERTENCIA**: Esto eliminará TODOS los recursos incluyendo datos!

## Costos Estimados

Para ambiente dev con uso ligero:
- **Por hora**: ~$0.07
- **Por día**: ~$1.70
- **Por mes**: ~$60-90

**Tip**: Destruye el ambiente cuando no lo uses para ahorrar costos.

## Siguientes Pasos

1. ✅ Explora el código de las funciones Lambda
2. ✅ Modifica las reglas de EventBridge
3. ✅ Agrega más funciones Lambda
4. ✅ Implementa API Gateway para "FakeAPI Bank"
5. ✅ Agrega CloudWatch Dashboards
6. ✅ Configura alarmas de CloudWatch
7. ✅ Implementa CI/CD con GitHub Actions

## Recursos Útiles

- 📖 [Documentación Completa](./README.md)
- 🏗️ [Diagrama de Arquitectura](./ARCHITECTURE.md)
- 🔧 [Módulos Terraform](./modules/)
- 💻 [Código Lambda](./lambda-functions/)
- 🛠️ [Scripts de Utilidad](./scripts/)

## Soporte

Si tienes problemas:
1. Revisa los logs de CloudWatch
2. Verifica los permisos de IAM
3. Asegúrate de que las credenciales de AWS estén configuradas
4. Revisa el archivo ARCHITECTURE.md para entender el flujo

## ¡Éxito! 🎉

Si llegaste hasta aquí, ¡ya tienes una arquitectura serverless event-driven funcionando en AWS!
