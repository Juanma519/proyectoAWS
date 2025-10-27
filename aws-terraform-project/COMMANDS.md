# 🛠️ Comandos Útiles

Referencia rápida de comandos útiles para trabajar con este proyecto.

## 📦 Instalación y Configuración

```bash
# Verificar versión de Terraform
terraform version

# Verificar versión de AWS CLI
aws --version

# Verificar credenciales de AWS
aws sts get-caller-identity

# Configurar región de AWS
aws configure set region us-east-1

# Instalar dependencias de todas las funciones Lambda
for dir in lambda-functions/function{1,2,3}; do
  cd $dir && npm install && cd -
done
```

## 🚀 Despliegue

```bash
# Desplegar ambiente dev (recomendado)
./scripts/deploy.sh dev

# O manualmente
cd environments/dev
terraform init
terraform plan
terraform apply

# Ver outputs
terraform output

# Ver output específico
terraform output vpc_id
terraform output -json | jq
```

## 🧪 Pruebas

```bash
# Ejecutar tests automáticos
./scripts/test-flow.sh dev

# Enviar evento de prueba a EventBridge
aws events put-events \
    --entries '[{
        "Source": "custom.rds.processor",
        "DetailType": "RDS Event Processed",
        "Detail": "{\"test\": \"data\", \"timestamp\": \"'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'\"}"
    }]'

# Invocar Lambda directamente
aws lambda invoke \
    --function-name aws-architecture-dev-rds-processor \
    --payload '{"test": "data"}' \
    response.json

cat response.json | jq
```

## 📊 Monitoreo

### CloudWatch Logs

```bash
# Ver logs de Lambda en tiempo real
aws logs tail /aws/lambda/aws-architecture-dev-rds-processor --follow
aws logs tail /aws/lambda/aws-architecture-dev-eventbridge-router --follow
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --follow

# Ver logs de las últimas 5 minutos
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --since 5m

# Ver logs con formato JSON
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --format json

# Buscar en logs
aws logs filter-log-events \
    --log-group-name /aws/lambda/aws-architecture-dev-sqs-processor \
    --filter-pattern "ERROR"
```

### Métricas

```bash
# Ver métricas de Lambda
aws cloudwatch get-metric-statistics \
    --namespace AWS/Lambda \
    --metric-name Invocations \
    --dimensions Name=FunctionName,Value=aws-architecture-dev-sqs-processor \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
    --period 300 \
    --statistics Sum

# Ver errores de Lambda
aws cloudwatch get-metric-statistics \
    --namespace AWS/Lambda \
    --metric-name Errors \
    --dimensions Name=FunctionName,Value=aws-architecture-dev-sqs-processor \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
    --period 300 \
    --statistics Sum
```

## 🗂️ Verificación de Recursos

### Lambda Functions

```bash
# Listar todas las funciones Lambda del proyecto
aws lambda list-functions \
    --query 'Functions[?starts_with(FunctionName, `aws-architecture-dev`)].FunctionName' \
    --output table

# Ver configuración de una función
aws lambda get-function \
    --function-name aws-architecture-dev-sqs-processor

# Ver variables de entorno
aws lambda get-function-configuration \
    --function-name aws-architecture-dev-sqs-processor \
    --query 'Environment.Variables'
```

### SQS

```bash
# Listar colas
aws sqs list-queues \
    --query 'QueueUrls[?contains(@, `aws-architecture-dev`)]'

# Ver atributos de la cola
aws sqs get-queue-attributes \
    --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text) \
    --attribute-names All

# Ver mensajes en la cola (sin eliminarlos)
aws sqs receive-message \
    --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text) \
    --max-number-of-messages 10

# Enviar mensaje de prueba a SQS
aws sqs send-message \
    --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text) \
    --message-body '{"test": "manual message"}'

# Purgar cola (eliminar todos los mensajes)
aws sqs purge-queue \
    --queue-url $(aws sqs list-queues --query 'QueueUrls[?contains(@, `aws-architecture-dev-queue`)]' --output text)
```

### DynamoDB

```bash
# Listar tablas
aws dynamodb list-tables \
    --query 'TableNames[?contains(@, `aws-architecture-dev`)]'

# Describir tabla
aws dynamodb describe-table \
    --table-name aws-architecture-dev-table

# Escanear tabla (primeros 10 items)
aws dynamodb scan \
    --table-name aws-architecture-dev-table \
    --limit 10

# Contar items
aws dynamodb scan \
    --table-name aws-architecture-dev-table \
    --select COUNT

# Obtener item específico
aws dynamodb get-item \
    --table-name aws-architecture-dev-table \
    --key '{"id": {"S": "test-id"}}'

# Insertar item de prueba
aws dynamodb put-item \
    --table-name aws-architecture-dev-table \
    --item '{
        "id": {"S": "test-'$(date +%s)'"},
        "timestamp": {"S": "'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'"},
        "data": {"S": "test data"}
    }'
```

### S3

```bash
# Listar buckets del proyecto
aws s3 ls | grep aws-architecture-dev

# Listar archivos en el bucket
aws s3 ls s3://aws-architecture-dev-data-bucket/processed/ --recursive

# Ver contenido de un archivo
aws s3 cp s3://aws-architecture-dev-data-bucket/processed/2024-01-01/test.json - | jq

# Subir archivo de prueba
echo '{"test": "data"}' | aws s3 cp - s3://aws-architecture-dev-data-bucket/test.json

# Descargar archivo
aws s3 cp s3://aws-architecture-dev-data-bucket/processed/2024-01-01/test.json ./

# Eliminar archivo
aws s3 rm s3://aws-architecture-dev-data-bucket/test.json

# Vaciar bucket
aws s3 rm s3://aws-architecture-dev-data-bucket/ --recursive
```

### RDS

```bash
# Listar instancias RDS
aws rds describe-db-instances \
    --query 'DBInstances[?DBInstanceIdentifier==`aws-architecture-dev-db`]'

# Ver endpoint de RDS
aws rds describe-db-instances \
    --db-instance-identifier aws-architecture-dev-db \
    --query 'DBInstances[0].Endpoint.Address' \
    --output text

# Ver eventos de RDS
aws rds describe-events \
    --source-identifier aws-architecture-dev-db \
    --source-type db-instance

# Conectar a RDS (requiere contraseña)
PGPASSWORD=$TF_VAR_rds_master_password psql \
    -h $(aws rds describe-db-instances --db-instance-identifier aws-architecture-dev-db --query 'DBInstances[0].Endpoint.Address' --output text) \
    -U admin \
    -d appdb
```

### EventBridge

```bash
# Listar reglas
aws events list-rules \
    --name-prefix aws-architecture-dev

# Describir regla
aws events describe-rule \
    --name aws-architecture-dev-rds-events

# Listar targets de una regla
aws events list-targets-by-rule \
    --rule aws-architecture-dev-rds-events

# Deshabilitar regla
aws events disable-rule \
    --name aws-architecture-dev-rds-events

# Habilitar regla
aws events enable-rule \
    --name aws-architecture-dev-rds-events
```

### VPC

```bash
# Ver VPC
aws ec2 describe-vpcs \
    --filters "Name=tag:Environment,Values=dev"

# Ver subnets
aws ec2 describe-subnets \
    --filters "Name=tag:Environment,Values=dev"

# Ver security groups
aws ec2 describe-security-groups \
    --filters "Name=tag:Environment,Values=dev"

# Ver NAT Gateway
aws ec2 describe-nat-gateways \
    --filter "Name=tag:Environment,Values=dev"

# Ver VPC Endpoints
aws ec2 describe-vpc-endpoints \
    --filters "Name=tag:Environment,Values=dev"
```

## 🔍 Terraform

```bash
# Ver estado actual
cd environments/dev
terraform state list

# Ver recurso específico
terraform state show module.vpc.aws_vpc.main

# Importar recurso existente
terraform import module.vpc.aws_vpc.main vpc-xxxxx

# Refrescar estado
terraform refresh

# Ver plan sin aplicar
terraform plan

# Aplicar solo un módulo
terraform apply -target=module.lambda_sqs_processor

# Destruir solo un recurso
terraform destroy -target=module.s3

# Ver outputs
terraform output
terraform output -json | jq

# Formatear código
terraform fmt -recursive

# Validar configuración
terraform validate

# Ver gráfico de dependencias
terraform graph | dot -Tpng > graph.png
```

## 🧹 Limpieza

```bash
# Destruir todo (con confirmación)
./scripts/destroy.sh dev

# O manualmente
cd environments/dev
terraform destroy

# Limpiar archivos temporales de Terraform
rm -rf .terraform
rm -f .terraform.lock.hcl
rm -f terraform.tfstate*
rm -f tfplan

# Limpiar node_modules de Lambda
find lambda-functions -name "node_modules" -type d -exec rm -rf {} +

# Limpiar zips de Lambda
find lambda-functions -name "*.zip" -type f -delete
```

## 📈 Costos

```bash
# Ver costos actuales (requiere Cost Explorer habilitado)
aws ce get-cost-and-usage \
    --time-period Start=$(date -u -d '30 days ago' +%Y-%m-%d),End=$(date -u +%Y-%m-%d) \
    --granularity MONTHLY \
    --metrics BlendedCost \
    --group-by Type=TAG,Key=Environment

# Usar herramientas de terceros
# Infracost (estimar costos antes de deploy)
# brew install infracost
# infracost breakdown --path environments/dev
```

## 🔐 Seguridad

```bash
# Escanear código con tfsec
# brew install tfsec
tfsec .

# Escanear con Checkov
# pip install checkov
checkov -d .

# Ver políticas IAM de Lambda
aws lambda get-policy \
    --function-name aws-architecture-dev-sqs-processor

# Auditar permisos
aws iam simulate-principal-policy \
    --policy-source-arn $(aws lambda get-function --function-name aws-architecture-dev-sqs-processor --query 'Configuration.Role' --output text) \
    --action-names dynamodb:PutItem s3:PutObject
```

## 🐛 Debug

```bash
# Ver logs de error de Lambda
aws logs filter-log-events \
    --log-group-name /aws/lambda/aws-architecture-dev-sqs-processor \
    --filter-pattern "ERROR" \
    --start-time $(date -u -d '1 hour ago' +%s)000

# Ver stack traces
aws logs filter-log-events \
    --log-group-name /aws/lambda/aws-architecture-dev-sqs-processor \
    --filter-pattern "at " \
    --start-time $(date -u -d '1 hour ago' +%s)000

# Ver timeout errors
aws logs filter-log-events \
    --log-group-name /aws/lambda/aws-architecture-dev-sqs-processor \
    --filter-pattern "Task timed out"

# Test Lambda localmente con SAM
# sam local invoke -e test-event.json
```

## 🔄 Actualizaciones

```bash
# Actualizar código de Lambda sin cambiar infraestructura
cd lambda-functions/function3
npm install
cd ../../environments/dev
terraform apply -target=module.lambda_sqs_processor

# Actualizar solo variables de entorno
terraform apply -target=module.lambda_sqs_processor.aws_lambda_function.main

# Forzar recreación de recurso
terraform taint module.lambda_sqs_processor.aws_lambda_function.main
terraform apply
```

## 📝 Aliases Útiles

Agregar a tu `~/.bashrc` o `~/.zshrc`:

```bash
# Terraform
alias tf='terraform'
alias tfi='terraform init'
alias tfp='terraform plan'
alias tfa='terraform apply'
alias tfd='terraform destroy'
alias tfo='terraform output'
alias tff='terraform fmt -recursive'
alias tfv='terraform validate'

# AWS Lambda
alias lambda-logs='aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --follow'
alias lambda-list='aws lambda list-functions --query "Functions[?starts_with(FunctionName, \`aws-architecture-dev\`)].FunctionName" --output table'

# Project specific
alias deploy='./scripts/deploy.sh dev'
alias destroy='./scripts/destroy.sh dev'
alias test-flow='./scripts/test-flow.sh dev'
```

## 🎯 Troubleshooting Rápido

```bash
# Lambda no se ejecuta
aws lambda get-function-configuration --function-name aws-architecture-dev-sqs-processor | jq '.State'

# SQS no recibe mensajes
aws sqs get-queue-attributes --queue-url $QUEUE_URL --attribute-names ApproximateNumberOfMessages

# RDS no accesible
aws rds describe-db-instances --db-instance-identifier aws-architecture-dev-db | jq '.DBInstances[0].DBInstanceStatus'

# NAT Gateway no funciona
aws ec2 describe-nat-gateways --filter "Name=tag:Environment,Values=dev" | jq '.NatGateways[0].State'
```

---

**💡 Tip**: Guarda este archivo como referencia y personaliza los comandos según tus necesidades.
