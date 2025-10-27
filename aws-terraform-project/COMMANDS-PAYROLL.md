# 📝 Referencia de Comandos - Sistema de Nómina

Comandos útiles para operación y mantenimiento del sistema de procesamiento de nómina.

---

## 🚀 Terraform

### Inicialización y Despliegue

```bash
# Navegar al ambiente
cd environments/dev

# Inicializar Terraform (primera vez)
terraform init

# Ver plan de cambios
terraform plan

# Aplicar cambios
terraform apply

# Aplicar sin confirmación (usar con cuidado)
terraform apply -auto-approve

# Ver estado actual
terraform show

# Listar recursos
terraform state list

# Ver outputs
terraform output
terraform output -json
terraform output -raw dynamodb_payroll_table_name
```

### Destrucción

```bash
# Destruir toda la infraestructura
terraform destroy

# Destruir recurso específico
terraform destroy -target=module.lambda_employee_extractor

# Ver plan de destrucción
terraform plan -destroy
```

### Troubleshooting Terraform

```bash
# Refrescar estado
terraform refresh

# Validar configuración
terraform validate

# Formatear archivos
terraform fmt -recursive

# Ver graph de dependencias
terraform graph | dot -Tpng > graph.png

# Importar recurso existente
terraform import module.dynamodb_payroll.aws_dynamodb_table.main payroll-dev-payroll

# Eliminar recurso del estado (sin destruir)
terraform state rm module.lambda_employee_extractor
```

---

## 🗄️ RDS / PostgreSQL

### Conexión

```bash
# Obtener endpoint
RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
RDS_PASSWORD="ChangeMe123!"  # Tu contraseña

# Conectar con psql
PGPASSWORD="$RDS_PASSWORD" psql -h $RDS_ENDPOINT -U admin -d appdb

# Conectar y ejecutar comando
PGPASSWORD="$RDS_PASSWORD" psql -h $RDS_ENDPOINT -U admin -d appdb -c "SELECT COUNT(*) FROM empleados;"

# Ejecutar script SQL
PGPASSWORD="$RDS_PASSWORD" psql -h $RDS_ENDPOINT -U admin -d appdb -f scripts/init-rds.sql
```

### Consultas de Empleados

```bash
# Ver todos los empleados activos
psql -h $RDS_ENDPOINT -U admin -d appdb <<EOF
SELECT 
  empleado_id,
  nombre || ' ' || apellido AS nombre_completo,
  departamento,
  salario_base,
  bonificacion,
  salario_base + bonificacion AS salario_bruto
FROM empleados
WHERE activo = TRUE
ORDER BY empleado_id;
EOF

# Resumen por departamento
psql -h $RDS_ENDPOINT -U admin -d appdb <<EOF
SELECT * FROM resumen_nomina;
EOF

# Agregar nuevo empleado
psql -h $RDS_ENDPOINT -U admin -d appdb <<EOF
INSERT INTO empleados (nombre, apellido, cuenta_bancaria, salario_base, bonificacion, departamento, puesto)
VALUES ('Ana', 'García', 'ACC-2001', 4000.00, 600.00, 'Tecnología', 'DevOps Engineer');
EOF

# Desactivar empleado
psql -h $RDS_ENDPOINT -U admin -d appdb <<EOF
UPDATE empleados SET activo = FALSE WHERE empleado_id = 5;
EOF

# Ver historial de nómina (si existe)
psql -h $RDS_ENDPOINT -U admin -d appdb <<EOF
SELECT * FROM payroll_history ORDER BY fecha_procesamiento DESC LIMIT 10;
EOF
```

### Backup y Restore

```bash
# Crear backup
pg_dump -h $RDS_ENDPOINT -U admin -d appdb > backup-$(date +%Y%m%d).sql

# Restaurar desde backup
psql -h $RDS_ENDPOINT -U admin -d appdb < backup-20240120.sql

# Backup solo de tabla empleados
pg_dump -h $RDS_ENDPOINT -U admin -d appdb -t empleados > empleados-backup.sql
```

---

## 🔧 Lambda

### Listar Funciones

```bash
# Listar todas las funciones
aws lambda list-functions \
  --query 'Functions[].FunctionName' \
  --output table

# Funciones del proyecto
aws lambda list-functions \
  --query 'Functions[?contains(FunctionName, `payroll`)].FunctionName'
```

### Invocar Funciones

```bash
# Employee Extractor (trigger manual de nómina)
LAMBDA_EXTRACTOR=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')

aws lambda invoke \
  --function-name $LAMBDA_EXTRACTOR \
  --payload '{"month":"2024-01"}' \
  output.json

cat output.json

# Con logs
aws lambda invoke \
  --function-name $LAMBDA_EXTRACTOR \
  --payload '{"month":"2024-01"}' \
  --log-type Tail \
  output.json \
  --query 'LogResult' \
  --output text | base64 -d
```

### Ver Configuración

```bash
# Configuración completa
aws lambda get-function-configuration \
  --function-name $LAMBDA_EXTRACTOR

# Solo variables de entorno
aws lambda get-function-configuration \
  --function-name $LAMBDA_EXTRACTOR \
  | jq '.Environment.Variables'

# Ver código fuente (URL de descarga)
aws lambda get-function \
  --function-name $LAMBDA_EXTRACTOR \
  | jq '.Code.Location'
```

### Actualizar Función

```bash
# Actualizar código desde ZIP local
cd lambda-functions/function1
zip -r function.zip .
aws lambda update-function-code \
  --function-name $LAMBDA_EXTRACTOR \
  --zip-file fileb://function.zip

# Actualizar variables de entorno
aws lambda update-function-configuration \
  --function-name $LAMBDA_EXTRACTOR \
  --environment "Variables={ENVIRONMENT=prod,SQS_QUEUE_URL=https://sqs...}"
```

---

## 📊 DynamoDB

### Scan y Query

```bash
TABLE=$(terraform output -raw dynamodb_payroll_table_name)

# Ver todos los registros (limitado)
aws dynamodb scan \
  --table-name $TABLE \
  --max-items 10

# Ver con formato bonito
aws dynamodb scan \
  --table-name $TABLE \
  --max-items 5 \
  | jq '.Items[] | {
      EmpleadoID: .EmpleadoID.S,
      Periodo: .SK.S,
      SalarioNeto: .SalarioNeto.N,
      Estado: .EstadoPago.S
    }'

# Query por empleado específico
aws dynamodb query \
  --table-name $TABLE \
  --key-condition-expression "EmpleadoID = :id" \
  --expression-attribute-values '{":id":{"S":"1"}}'

# Query por empleado y período
aws dynamodb query \
  --table-name $TABLE \
  --key-condition-expression "EmpleadoID = :id AND SK = :sk" \
  --expression-attribute-values '{
    ":id":{"S":"1"},
    ":sk":{"S":"PAYROLL#2024-01"}
  }'

# Filtrar por estado de pago
aws dynamodb scan \
  --table-name $TABLE \
  --filter-expression "EstadoPago = :status" \
  --expression-attribute-values '{":status":{"S":"Pagado"}}'
```

### Operaciones CRUD

```bash
# Get item específico
aws dynamodb get-item \
  --table-name $TABLE \
  --key '{
    "EmpleadoID": {"S": "1"},
    "SK": {"S": "PAYROLL#2024-01"}
  }'

# Put item (crear/actualizar)
aws dynamodb put-item \
  --table-name $TABLE \
  --item '{
    "EmpleadoID": {"S": "999"},
    "SK": {"S": "PAYROLL#2024-01"},
    "Nombre": {"S": "Test"},
    "SalarioNeto": {"N": "1000"},
    "EstadoPago": {"S": "PendienteCalculo"}
  }'

# Update item
aws dynamodb update-item \
  --table-name $TABLE \
  --key '{
    "EmpleadoID": {"S": "1"},
    "SK": {"S": "PAYROLL#2024-01"}
  }' \
  --update-expression "SET EstadoPago = :status" \
  --expression-attribute-values '{":status":{"S":"Pagado"}}'

# Delete item
aws dynamodb delete-item \
  --table-name $TABLE \
  --key '{
    "EmpleadoID": {"S": "999"},
    "SK": {"S": "PAYROLL#2024-01"}
  }'
```

### Estadísticas

```bash
# Describir tabla
aws dynamodb describe-table \
  --table-name $TABLE \
  | jq '{
      TableName: .Table.TableName,
      ItemCount: .Table.ItemCount,
      TableSizeBytes: .Table.TableSizeBytes,
      BillingMode: .Table.BillingModeSummary.BillingMode,
      StreamEnabled: .Table.StreamSpecification.StreamEnabled
    }'

# Contar items por estado
aws dynamodb scan \
  --table-name $TABLE \
  --output json | jq '
    .Items 
    | group_by(.EstadoPago.S) 
    | map({
        Estado: .[0].EstadoPago.S,
        Cantidad: length,
        Total: (map(.SalarioNeto.N | tonumber) | add)
      })'
```

---

## 📨 SQS

### Operaciones de Cola

```bash
QUEUE_URL=$(terraform output -raw sqs_employee_queue_url)

# Ver atributos de la cola
aws sqs get-queue-attributes \
  --queue-url $QUEUE_URL \
  --attribute-names All \
  | jq '.Attributes | {
      ApproximateNumberOfMessages,
      ApproximateNumberOfMessagesNotVisible,
      ApproximateNumberOfMessagesDelayed
    }'

# Recibir mensaje (sin eliminar)
aws sqs receive-message \
  --queue-url $QUEUE_URL \
  --max-number-of-messages 1 \
  --visibility-timeout 10

# Recibir y ver cuerpo del mensaje
aws sqs receive-message \
  --queue-url $QUEUE_URL \
  --max-number-of-messages 1 \
  | jq '.Messages[0].Body | fromjson'

# Enviar mensaje manualmente
aws sqs send-message \
  --queue-url $QUEUE_URL \
  --message-body '{
    "empleadoId": "1",
    "nombre": "Juan",
    "salarioBase": 3500,
    "mesProcesamiento": "2024-01"
  }'

# Purgar cola (eliminar todos los mensajes)
aws sqs purge-queue --queue-url $QUEUE_URL
```

### Dead Letter Queue

```bash
# Obtener URL de DLQ
DLQ_URL=$(terraform output -raw sqs_employee_queue_url | sed 's/-queue/-queue-dlq/')

# Ver mensajes en DLQ
aws sqs receive-message \
  --queue-url $DLQ_URL \
  --max-number-of-messages 10

# Contar mensajes en DLQ
aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names ApproximateNumberOfMessages \
  | jq '.Attributes.ApproximateNumberOfMessages'
```

---

## 🪣 S3

### Operaciones Básicas

```bash
BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name)

# Listar contenido
aws s3 ls s3://$BUCKET/

# Ver tax-rules.json
aws s3 cp s3://$BUCKET/tax-rules.json - | jq .

# Subir archivo actualizado
aws s3 cp payroll-rules/tax-rules.json s3://$BUCKET/tax-rules.json

# Sincronizar directorio completo
aws s3 sync payroll-rules/ s3://$BUCKET/

# Descargar archivo
aws s3 cp s3://$BUCKET/tax-rules.json ./downloaded-rules.json

# Ver versiones (si versioning está habilitado)
aws s3api list-object-versions \
  --bucket $BUCKET \
  --prefix tax-rules.json

# Ver metadata
aws s3api head-object \
  --bucket $BUCKET \
  --key tax-rules.json
```

---

## 📅 EventBridge

### Ver Reglas

```bash
RULE_NAME=$(terraform output -raw eventbridge_monthly_payroll_rule_name)

# Describir regla
aws events describe-rule --name $RULE_NAME

# Ver targets de la regla
aws events list-targets-by-rule \
  --rule $RULE_NAME

# Ver reglas del proyecto
aws events list-rules \
  --name-prefix "payroll"

# Deshabilitar regla (pausar ejecución mensual)
aws events disable-rule --name $RULE_NAME

# Habilitar regla
aws events enable-rule --name $RULE_NAME
```

### Trigger Manual

```bash
# Enviar evento de prueba
aws events put-events \
  --entries '[{
    "Source": "custom.payroll.test",
    "DetailType": "Manual Trigger",
    "Detail": "{\"month\":\"2024-01\"}",
    "Resources": []
  }]'
```

---

## 📋 CloudWatch Logs

### Ver Logs de Lambda

```bash
# Listar log groups
aws logs describe-log-groups \
  --log-group-name-prefix "/aws/lambda/payroll"

# Ver logs recientes (últimos 5 minutos)
LAMBDA_NAME=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws logs tail /aws/lambda/$LAMBDA_NAME --since 5m

# Seguir logs en tiempo real
aws logs tail /aws/lambda/$LAMBDA_NAME --follow

# Buscar errores
aws logs filter-log-events \
  --log-group-name /aws/lambda/$LAMBDA_NAME \
  --filter-pattern "ERROR"

# Ver logs entre fechas
aws logs filter-log-events \
  --log-group-name /aws/lambda/$LAMBDA_NAME \
  --start-time $(date -u -d '2024-01-01 00:00:00' +%s)000 \
  --end-time $(date -u -d '2024-01-02 00:00:00' +%s)000
```

### Crear Alarmas

```bash
# Alarma para errores de Lambda
aws cloudwatch put-metric-alarm \
  --alarm-name payroll-lambda-errors \
  --alarm-description "Alert when Lambda has errors" \
  --metric-name Errors \
  --namespace AWS/Lambda \
  --statistic Sum \
  --period 300 \
  --threshold 5 \
  --comparison-operator GreaterThanThreshold \
  --evaluation-periods 1 \
  --dimensions Name=FunctionName,Value=$LAMBDA_NAME

# Ver alarmas
aws cloudwatch describe-alarms \
  --alarm-name-prefix "payroll"
```

---

## 🔍 Monitoreo y Métricas

### Lambda Metrics

```bash
# Invocaciones últimas 24 horas
aws cloudwatch get-metric-statistics \
  --namespace AWS/Lambda \
  --metric-name Invocations \
  --dimensions Name=FunctionName,Value=$LAMBDA_NAME \
  --start-time $(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 3600 \
  --statistics Sum

# Duración promedio
aws cloudwatch get-metric-statistics \
  --namespace AWS/Lambda \
  --metric-name Duration \
  --dimensions Name=FunctionName,Value=$LAMBDA_NAME \
  --start-time $(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 3600 \
  --statistics Average
```

### DynamoDB Metrics

```bash
# Consumo de capacidad de lectura
aws cloudwatch get-metric-statistics \
  --namespace AWS/DynamoDB \
  --metric-name ConsumedReadCapacityUnits \
  --dimensions Name=TableName,Value=$TABLE \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum
```

---

## 🛠️ Scripts de Utilidad

### Limpiar Logs Antiguos

```bash
#!/bin/bash
# Eliminar logs de más de 7 días
for log_group in $(aws logs describe-log-groups --query 'logGroups[?contains(logGroupName, `payroll`)].logGroupName' --output text); do
  echo "Configurando retención de $log_group a 7 días..."
  aws logs put-retention-policy \
    --log-group-name $log_group \
    --retention-in-days 7
done
```

### Backup Completo

```bash
#!/bin/bash
# Backup de configuración completa
BACKUP_DIR="backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p $BACKUP_DIR

# Terraform state
cd environments/dev
terraform state pull > ../../$BACKUP_DIR/terraform.tfstate

# DynamoDB
TABLE=$(terraform output -raw dynamodb_payroll_table_name)
aws dynamodb scan --table-name $TABLE > ../../$BACKUP_DIR/dynamodb-data.json

# S3
BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name)
aws s3 sync s3://$BUCKET/ ../../$BACKUP_DIR/s3-data/

# RDS
RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
pg_dump -h $RDS_ENDPOINT -U admin -d appdb > ../../$BACKUP_DIR/rds-dump.sql

echo "Backup completo en: $BACKUP_DIR"
```

### Ejecutar Nómina Completa

```bash
#!/bin/bash
# Script para ejecutar nómina completa de forma manual
cd environments/dev

echo "Iniciando procesamiento de nómina..."

# 1. Trigger Lambda Extractor
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws lambda invoke --function-name $LAMBDA --payload '{}' /tmp/output.json
echo "✓ Empleados extraídos"

# 2. Esperar procesamiento (SQS → Lambda Calculator)
echo "⏳ Esperando procesamiento (60s)..."
sleep 60

# 3. Verificar resultados en DynamoDB
TABLE=$(terraform output -raw dynamodb_payroll_table_name)
TOTAL=$(aws dynamodb scan --table-name $TABLE --select COUNT | jq '.Count')
echo "✓ Total registros procesados: $TOTAL"

# 4. Ver resumen por estado
aws dynamodb scan --table-name $TABLE | jq '
  .Items 
  | group_by(.EstadoPago.S) 
  | map({Estado: .[0].EstadoPago.S, Cantidad: length})'

echo "✅ Nómina completada"
```

---

## 📊 Dashboard en Consola

### URLs Rápidas (sustituir REGION y ACCOUNT_ID)

```bash
REGION="us-east-1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# Lambda Console
echo "https://$REGION.console.aws.amazon.com/lambda/home?region=$REGION#/functions"

# DynamoDB Console
echo "https://$REGION.console.aws.amazon.com/dynamodbv2/home?region=$REGION#tables"

# CloudWatch Logs
echo "https://$REGION.console.aws.amazon.com/cloudwatch/home?region=$REGION#logsV2:log-groups"

# EventBridge Rules
echo "https://$REGION.console.aws.amazon.com/events/home?region=$REGION#/rules"

# SQS Queues
echo "https://$REGION.console.aws.amazon.com/sqs/v2/home?region=$REGION#/queues"
```

---

## 🔐 Seguridad

### Ver Políticas IAM

```bash
# Políticas de Lambda
LAMBDA_ROLE=$(aws lambda get-function-configuration \
  --function-name $LAMBDA_NAME \
  --query 'Role' --output text)

aws iam get-role --role-name $(basename $LAMBDA_ROLE)

# Políticas adjuntas
aws iam list-attached-role-policies --role-name $(basename $LAMBDA_ROLE)
```

### Rotar Credenciales RDS

```bash
# Generar nueva contraseña
NEW_PASSWORD=$(openssl rand -base64 32)

# Actualizar en RDS
RDS_ID=$(terraform output -raw rds_instance_id)
aws rds modify-db-instance \
  --db-instance-identifier $RDS_ID \
  --master-user-password "$NEW_PASSWORD" \
  --apply-immediately

# Actualizar en Secrets Manager (si se usa)
aws secretsmanager update-secret \
  --secret-id payroll-rds-credentials \
  --secret-string "{\"username\":\"admin\",\"password\":\"$NEW_PASSWORD\"}"
```

---

**Última actualización**: 2024-01-20  
**Versión**: 1.0
