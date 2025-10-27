# 🚀 Inicio Rápido - Sistema de Nómina AWS

Despliega el sistema completo de procesamiento de nómina en **menos de 10 minutos**.

---

## ⚡ Pre-requisitos (5 minutos)

### 1. Instalar Herramientas

```bash
# macOS
brew install terraform awscli jq postgresql

# Verificar instalación
terraform --version  # >= 1.0
aws --version        # >= 2.0
jq --version         # >= 1.6
psql --version       # >= 14.0
```

### 2. Configurar AWS CLI

```bash
aws configure

# Ingresa:
# - AWS Access Key ID
# - AWS Secret Access Key
# - Default region: us-east-1
# - Default output format: json
```

### 3. Verificar Credenciales

```bash
aws sts get-caller-identity
# Debe mostrar tu Account ID y User ARN
```

---

## 🏗️ Despliegue (5 minutos)

### Paso 1: Clonar y Configurar

```bash
# Navegar al proyecto
cd aws-terraform-project/environments/dev

# Copiar archivo de ejemplo
cp terraform.tfvars.example terraform.tfvars

# Editar configuración (IMPORTANTE)
nano terraform.tfvars
```

**Configuración Mínima** (`terraform.tfvars`):
```hcl
# Proyecto
project_name = "payroll"
environment  = "dev"

# AWS
aws_region = "us-east-1"

# VPC
vpc_cidr             = "10.0.0.0/16"
availability_zones   = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.11.0/24", "10.0.12.0/24"]

# RDS
rds_instance_class  = "db.t3.micro"
rds_database_name   = "appdb"
rds_master_username = "admin"
rds_master_password = "ChangeMe123!"  # ⚠️ Cambiar por contraseña segura
```

### Paso 2: Inicializar Terraform

```bash
terraform init
```

**Salida esperada**:
```
Initializing modules...
Initializing the backend...
Initializing provider plugins...
Terraform has been successfully initialized!
```

### Paso 3: Planificar Despliegue

```bash
terraform plan
```

**Salida esperada**: 
```
Plan: 50+ resources to add, 0 to change, 0 to destroy.
```

### Paso 4: Aplicar Infraestructura

```bash
terraform apply
```

Cuando pregunte `Do you want to perform these actions?`, escribe **`yes`**

⏱️ **Tiempo estimado**: 5-8 minutos (RDS tarda más)

---

## 🗄️ Inicializar Base de Datos (2 minutos)

### Obtener Endpoint de RDS

```bash
# Desde environments/dev/
RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
echo "RDS Endpoint: $RDS_ENDPOINT"
```

### Ejecutar Script de Inicialización

```bash
# Conectar y ejecutar script
PGPASSWORD="ChangeMe123!" psql \
  -h $RDS_ENDPOINT \
  -U admin \
  -d appdb \
  -f ../../scripts/init-rds.sql
```

**Salida esperada**:
```
CREATE TABLE
CREATE INDEX
INSERT 0 20  # 20 empleados insertados
CREATE VIEW
```

### Verificar Datos

```bash
# Contar empleados activos
PGPASSWORD="ChangeMe123!" psql \
  -h $RDS_ENDPOINT \
  -U admin \
  -d appdb \
  -c "SELECT COUNT(*) FROM empleados WHERE activo = TRUE;"
```

**Resultado**: `20` empleados activos

---

## ✅ Verificación (2 minutos)

### 1. Verificar Recursos Creados

```bash
# Outputs de Terraform
terraform output

# Verificar específicos
terraform output dynamodb_payroll_table_name
terraform output sqs_employee_queue_url
terraform output s3_payroll_rules_bucket_name
```

### 2. Verificar Tax Rules en S3

```bash
BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name)
aws s3 ls s3://$BUCKET/

# Descargar y ver contenido
aws s3 cp s3://$BUCKET/tax-rules.json - | jq .
```

### 3. Verificar Funciones Lambda

```bash
aws lambda list-functions \
  --query 'Functions[?contains(FunctionName, `payroll`)].FunctionName'
```

**Salida esperada**:
```json
[
  "payroll-dev-employee-extractor",
  "payroll-dev-payroll-calculator",
  "payroll-dev-bank-payment"
]
```

---

## 🧪 Prueba del Sistema (3 minutos)

### Opción A: Script Automático

```bash
cd ../../scripts
./test-payroll-flow.sh
```

El script ejecutará:
- ✅ Verificación de tax rules
- ✅ Trigger manual de nómina
- ✅ Verificación de SQS
- ✅ Monitoreo de procesamiento
- ✅ Verificación de registros en DynamoDB
- ✅ Verificación de pagos

### Opción B: Prueba Manual

#### 1. Trigger Manual de Nómina

```bash
cd ../environments/dev
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')

aws lambda invoke \
  --function-name $LAMBDA \
  --payload '{"month":"2024-01"}' \
  output.json

cat output.json
```

#### 2. Verificar Mensajes en SQS

```bash
QUEUE_URL=$(terraform output -raw sqs_employee_queue_url)

# Esperar 5 segundos
sleep 5

# Ver mensaje de ejemplo (sin eliminarlo)
aws sqs receive-message \
  --queue-url $QUEUE_URL \
  --max-number-of-messages 1 \
  --visibility-timeout 1
```

#### 3. Verificar Procesamiento en DynamoDB

```bash
TABLE=$(terraform output -raw dynamodb_payroll_table_name)

# Esperar 10 segundos para procesamiento
sleep 10

# Ver registros
aws dynamodb scan \
  --table-name $TABLE \
  --max-items 3 \
  | jq '.Items[] | {
      Empleado: .EmpleadoID.S,
      Periodo: .SK.S,
      SalarioNeto: .SalarioNeto.N,
      Estado: .EstadoPago.S
    }'
```

#### 4. Verificar Logs de Lambda

```bash
# Calculator Lambda
CALC_LAMBDA=$(terraform output -json lambda_function_names | jq -r '.payroll_calculator')
aws logs tail /aws/lambda/$CALC_LAMBDA --since 5m

# Bank Payment Lambda
BANK_LAMBDA=$(terraform output -json lambda_function_names | jq -r '.bank_payment')
aws logs tail /aws/lambda/$BANK_LAMBDA --since 5m
```

---

## 📊 Ver Resultados

### DynamoDB - Registros de Nómina

```bash
TABLE=$(terraform output -raw dynamodb_payroll_table_name)

# Ver todos los registros procesados
aws dynamodb scan \
  --table-name $TABLE \
  --output json | jq '.Items | map({
    EmpleadoID: .EmpleadoID.S,
    Nombre: .Nombre.S,
    SalarioBruto: .SalarioBruto.N,
    SalarioNeto: .SalarioNeto.N,
    EstadoPago: .EstadoPago.S,
    TransactionID: .TransactionID.S
  })'
```

### Consultar Empleado Específico

```bash
# Ver nómina de empleado con ID 1
aws dynamodb query \
  --table-name $TABLE \
  --key-condition-expression "EmpleadoID = :id AND begins_with(SK, :prefix)" \
  --expression-attribute-values '{
    ":id": {"S": "1"},
    ":prefix": {"S": "PAYROLL#"}
  }' | jq .
```

### Ver Estados de Pago

```bash
# Contar por estado
aws dynamodb scan \
  --table-name $TABLE \
  --output json | jq '.Items | group_by(.EstadoPago.S) | map({
    Estado: .[0].EstadoPago.S,
    Cantidad: length
  })'
```

---

## 🎯 Siguiente Nivel

### Programar Ejecución Mensual

El sistema ya está configurado para ejecutarse automáticamente el **día 1 de cada mes a las 00:00 UTC**.

Para verificar:
```bash
RULE_NAME=$(terraform output -raw eventbridge_monthly_payroll_rule_name)

aws events describe-rule --name $RULE_NAME | jq '{
  Nombre: .Name,
  Estado: .State,
  Programacion: .ScheduleExpression,
  Descripcion: .Description
}'
```

### Modificar Horario

Edita `environments/dev/main.tf`:
```hcl
schedule_expression = "cron(0 0 1 * ? *)"  # Cambiar aquí
```

Ejemplos:
- `cron(0 0 1 * ? *)` - Día 1 a las 00:00 UTC
- `cron(0 12 15 * ? *)` - Día 15 a las 12:00 UTC
- `cron(0 0 * * ? *)` - Todos los días a las 00:00 UTC

Aplicar cambios:
```bash
terraform apply
```

---

## 🔧 Troubleshooting

### Problema: Terraform apply falla

**Error común**: "Error creating RDS instance: InvalidParameterValue"

**Solución**:
```bash
# Verificar que la contraseña cumple requisitos
# Mínimo 8 caracteres, sin caracteres especiales problemáticos
rds_master_password = "MySecurePass123!"
```

### Problema: Lambda no puede conectar a RDS

**Verificar**:
```bash
# Security Groups
aws ec2 describe-security-groups \
  --filters "Name=group-name,Values=*lambda*"

# VPC de Lambda
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws lambda get-function-configuration \
  --function-name $LAMBDA \
  | jq '.VpcConfig'
```

### Problema: No hay mensajes en SQS

**Verificar logs del Extractor**:
```bash
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws logs tail /aws/lambda/$LAMBDA --since 10m --follow
```

### Problema: DynamoDB vacío

**Verificar logs del Calculator**:
```bash
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.payroll_calculator')
aws logs tail /aws/lambda/$LAMBDA --since 10m --follow
```

---

## 🗑️ Limpieza (Opcional)

### Destruir Toda la Infraestructura

```bash
cd environments/dev
terraform destroy
```

⚠️ **ADVERTENCIA**: Esto eliminará:
- Todas las tablas de DynamoDB (datos de nómina)
- Base de datos RDS (datos de empleados)
- Buckets S3 (reglas fiscales)
- Todas las funciones Lambda
- VPC y componentes de red

### Destrucción Selectiva

```bash
# Solo destruir Lambda functions
terraform destroy -target=module.lambda_employee_extractor
terraform destroy -target=module.lambda_payroll_calculator
terraform destroy -target=module.lambda_bank_payment
```

---

## 📚 Documentación Adicional

- **Guía Completa**: `README-PAYROLL.md`
- **Arquitectura Detallada**: `ARCHITECTURE-PAYROLL.md`
- **Referencia de Comandos**: `COMMANDS.md`
- **Resumen del Proyecto**: `SUMMARY-PAYROLL.md`

---

## 🎉 ¡Listo!

Tu sistema de procesamiento de nómina está:

- ✅ **Desplegado** en AWS
- ✅ **Configurado** con 20 empleados de prueba
- ✅ **Programado** para ejecución mensual automática
- ✅ **Probado** y funcionando

### Próximos Pasos

1. **Agregar más empleados** a RDS
2. **Personalizar reglas fiscales** en S3
3. **Configurar alertas** en CloudWatch
4. **Revisar costos** en AWS Cost Explorer

---

**¿Problemas?** Consulta la sección de Troubleshooting o revisa `README-PAYROLL.md`

**Última actualización**: 2024-01-20
