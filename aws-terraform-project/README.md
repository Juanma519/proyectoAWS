# 💰 Sistema de Procesamiento de Nómina AWS

**Sistema automatizado de nómina mensual** construido con arquitectura serverless de AWS y Terraform.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.0-blue)](https://www.terraform.io/)
[![AWS](https://img.shields.io/badge/AWS-Serverless-orange)](https://aws.amazon.com/)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

---

## 🎯 ¿Qué es este proyecto?

Sistema completo de procesamiento de nómina que **automáticamente**:

1. 📅 **Ejecuta el día 1 de cada mes** a medianoche (EventBridge)
2. 👥 **Extrae empleados activos** desde RDS PostgreSQL
3. 💵 **Calcula salarios netos** aplicando reglas fiscales progresivas
4. 🏦 **Procesa pagos** mediante API bancaria simulada (FakeAPI)
5. 📊 **Audita todo** en DynamoDB con estados de pago

**Tiempo de procesamiento**: ~10 minutos para 1,000 empleados  
**Costo por ejecución**: ~$0.05 para 1,000 empleados

---

## 🚀 Inicio Rápido (5 minutos)

```bash
# 1. Clonar y navegar
cd aws-terraform-project/environments/dev

# 2. Configurar variables
cp terraform.tfvars.example terraform.tfvars
# Editar terraform.tfvars con tu configuración

# 3. Desplegar
terraform init
terraform apply

# 4. Inicializar base de datos con 20 empleados de prueba
RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
psql -h $RDS_ENDPOINT -U admin -d appdb -f ../../scripts/init-rds.sql

# 5. Probar el sistema
../../scripts/test-payroll-flow.sh
```

**¿Primera vez con Terraform?** Ver [Guía de Inicio Rápido →](QUICKSTART-PAYROLL.md)

---

## 🏗️ Arquitectura

```
EventBridge (Cron Monthly)
    ↓
Lambda 1: Employee Extractor
    ↓ (RDS Query)
    ↓
SQS Queue
    ↓
Lambda 2: Payroll Calculator
    ↓ (+ S3 Tax Rules)
    ↓
DynamoDB Table (with Streams)
    ↓
Lambda 3: Bank Payment Processor
    ↓ (FakeAPI)
    ↓
DynamoDB Update (Status: Pagado/Fallido)
```

**Ver diagrama completo**: [Arquitectura Detallada →](ARCHITECTURE-PAYROLL.md)

---

## 📊 Flujo de Procesamiento

### 1️⃣ Extracción (Lambda 1)
- **Trigger**: EventBridge cron `0 0 1 * ? *` (día 1 del mes)
- **Acción**: Query a RDS de empleados activos
- **Output**: Mensaje SQS por cada empleado

### 2️⃣ Cálculo (Lambda 2)
- **Trigger**: Mensajes SQS (batch de 10)
- **Acción**: 
  - Obtiene reglas fiscales desde S3 (cache 5 min)
  - Calcula impuesto progresivo + seguridad social
  - Guarda en DynamoDB con `EstadoPago = 'ListoParaPagar'`

### 3️⃣ Pago (Lambda 3)
- **Trigger**: DynamoDB Streams (filtro: `EstadoPago = 'ListoParaPagar'`)
- **Acción**:
  - Llama FakeAPI Bank (80% éxito, 20% fallo)
  - Actualiza `EstadoPago` a `'Pagado'` o `'Fallido'`
  - Registra `TransactionID`

---

## 💰 Reglas Fiscales

### Impuesto Progresivo

| Tramo | Desde | Hasta | Tasa |
|-------|-------|-------|------|
| 1 | $0 | $2,000 | **5%** |
| 2 | $2,001 | $4,000 | **10%** |
| 3 | $4,001 | $6,000 | **15%** |
| 4 | $6,001 | $10,000 | **20%** |
| 5 | $10,001+ | - | **25%** |

### Deducciones
- **Seguridad Social**: 6.5% del salario bruto
- **Seguro de Salud**: $150/mes
- **Retiro**: $200/mes

**Archivo**: `payroll-rules/tax-rules.json`

---

## 📁 Estructura del Proyecto

```
aws-terraform-project/
├── environments/
│   └── dev/
│       ├── main.tf                    # Configuración principal
│       ├── variables.tf               # Variables
│       ├── outputs.tf                 # Outputs
│       └── terraform.tfvars.example   # Ejemplo de variables
├── modules/
│   ├── vpc/                          # VPC con subnets públicas/privadas
│   ├── lambda/                       # Funciones Lambda
│   ├── dynamodb/                     # Tabla DynamoDB con Streams
│   ├── s3/                          # Bucket S3 para reglas
│   ├── sqs/                         # Cola SQS + DLQ
│   ├── rds/                         # Base de datos RDS PostgreSQL
│   └── eventbridge/                 # Reglas de EventBridge
├── lambda-functions/
│   ├── function1/                   # Employee Extractor
│   ├── function2/                   # Payroll Calculator
│   └── function3/                   # Bank Payment Processor
├── payroll-rules/
│   └── tax-rules.json              # Reglas fiscales
├── scripts/
│   ├── deploy.sh                   # Script de despliegue
│   ├── destroy.sh                  # Script de limpieza
│   ├── init-rds.sql               # Inicialización DB
│   └── test-payroll-flow.sh       # Tests end-to-end
└── docs/
    ├── README-PAYROLL.md          # Guía completa
    ├── ARCHITECTURE-PAYROLL.md    # Arquitectura detallada
    ├── QUICKSTART-PAYROLL.md      # Inicio rápido
    ├── COMMANDS-PAYROLL.md        # Referencia de comandos
    └── SUMMARY-PAYROLL.md         # Resumen del proyecto
```

---

## �️ Comandos Útiles

### Despliegue
```bash
cd environments/dev
terraform init       # Inicializar
terraform plan       # Ver cambios
terraform apply      # Aplicar cambios
```

### Operación
```bash
# Trigger manual de nómina
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws lambda invoke --function-name $LAMBDA --payload '{}' output.json

# Ver registros DynamoDB
TABLE=$(terraform output -raw dynamodb_payroll_table_name)
aws dynamodb scan --table-name $TABLE --max-items 5

# Ver logs de Lambda
aws logs tail /aws/lambda/$LAMBDA --follow
```

### Monitoreo
```bash
# Estado de la cola SQS
QUEUE_URL=$(terraform output -raw sqs_employee_queue_url)
aws sqs get-queue-attributes --queue-url $QUEUE_URL --attribute-names All

# Métricas de Lambda
aws cloudwatch get-metric-statistics \
  --namespace AWS/Lambda \
  --metric-name Invocations \
  --dimensions Name=FunctionName,Value=$LAMBDA \
  --start-time $(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 3600 \
  --statistics Sum
```

**Ver todos los comandos**: [Referencia Completa de Comandos →](COMMANDS-PAYROLL.md)

---

## 🧪 Testing

### Prueba Automática Completa

```bash
./scripts/test-payroll-flow.sh
```

**Verifica**:
- ✅ Reglas fiscales en S3
- ✅ Extracción de empleados desde RDS
- ✅ Mensajes en SQS
- ✅ Cálculo de nómina en Lambda
- ✅ Registros en DynamoDB
- ✅ Procesamiento de pagos
- ✅ Estados finales

### Pruebas Manuales

```bash
# 1. Consultar empleados en RDS
RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
psql -h $RDS_ENDPOINT -U admin -d appdb -c "SELECT * FROM empleados LIMIT 5;"

# 2. Trigger Lambda manualmente
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
aws lambda invoke --function-name $LAMBDA --payload '{"month":"2024-01"}' output.json

# 3. Ver cola SQS
QUEUE_URL=$(terraform output -raw sqs_employee_queue_url)
aws sqs receive-message --queue-url $QUEUE_URL --max-number-of-messages 1

# 4. Verificar DynamoDB
TABLE=$(terraform output -raw dynamodb_payroll_table_name)
aws dynamodb query --table-name $TABLE \
  --key-condition-expression "EmpleadoID = :id" \
  --expression-attribute-values '{":id":{"S":"1"}}'
```

---

## 📚 Documentación Completa

| Documento | Descripción | Cuando Usar |
|-----------|-------------|-------------|
| [**QUICKSTART-PAYROLL.md**](QUICKSTART-PAYROLL.md) | Guía de inicio rápido (5 min) | Primera vez con el proyecto |
| [**README-PAYROLL.md**](README-PAYROLL.md) | Guía completa del usuario | Referencia general |
| [**ARCHITECTURE-PAYROLL.md**](ARCHITECTURE-PAYROLL.md) | Arquitectura y diagramas técnicos | Entender el diseño |
| [**COMMANDS-PAYROLL.md**](COMMANDS-PAYROLL.md) | Referencia de comandos | Operación día a día |
| [**SUMMARY-PAYROLL.md**](SUMMARY-PAYROLL.md) | Resumen del proyecto | Vista general rápida |

---

## 🔐 Seguridad

### Implementado
- ✅ **VPC privada** con subnets aisladas
- ✅ **VPC Endpoints** para S3 y DynamoDB (sin tráfico internet)
- ✅ **Security Groups** restrictivos
- ✅ **IAM Roles** con políticas de mínimo privilegio
- ✅ **Secrets Manager** para credenciales RDS
- ✅ **Encriptación en reposo** (S3, DynamoDB, RDS)
- ✅ **DLQ** para recuperación de errores

### Recomendaciones para Producción
- [ ] Habilitar AWS WAF para protección de APIs
- [ ] Configurar AWS Config para compliance
- [ ] Implementar AWS CloudTrail para auditoría
- [ ] Usar KMS para gestión de claves
- [ ] Configurar MFA para acceso a recursos críticos

---

## 💰 Costos

### Estimación Mensual (Ambiente Dev)

| Servicio | Configuración | Costo Mensual |
|----------|---------------|---------------|
| RDS PostgreSQL | db.t3.micro | ~$15 |
| Lambda | 3 funciones (1 ejecución/mes) | <$1 |
| DynamoDB | PAY_PER_REQUEST | ~$1 |
| S3 | 1 GB | <$1 |
| VPC NAT Gateway | 1 NAT | ~$32 |
| EventBridge | 1 regla | $0 |
| SQS | Standard | <$1 |
| **TOTAL** | | **~$50/mes** |

### Costo por Ejecución de Nómina

- **1,000 empleados**: ~$0.05
- **10,000 empleados**: ~$0.51

### Optimizaciones de Costo
- Usar Aurora Serverless v2 en lugar de RDS fijo
- Eliminar NAT Gateway si no se necesita acceso a internet
- Usar Reserved Capacity en DynamoDB para producción
- Implementar S3 Lifecycle policies para archivado

---

## 🐛 Troubleshooting

### Lambda no puede conectar a RDS

**Síntoma**: Error de timeout al conectar a RDS

**Solución**:
1. Verificar que Lambda esté en la misma VPC que RDS
2. Confirmar que Security Group de RDS permite entrada desde Lambda SG
3. Revisar que subnets tengan route tables configuradas

```bash
# Verificar configuración VPC de Lambda
aws lambda get-function-configuration --function-name $LAMBDA_NAME | jq '.VpcConfig'

# Ver Security Groups
aws ec2 describe-security-groups --filters "Name=group-name,Values=*lambda*"
```

### Mensajes en Dead Letter Queue

**Síntoma**: Mensajes aparecen en DLQ

**Solución**:
1. Revisar logs de Lambda Calculator
2. Verificar formato de mensajes en SQS
3. Confirmar que tax rules existen en S3

```bash
# Ver logs de errores
LAMBDA=$(terraform output -json lambda_function_names | jq -r '.payroll_calculator')
aws logs filter-log-events \
  --log-group-name /aws/lambda/$LAMBDA \
  --filter-pattern "ERROR"

# Ver mensajes en DLQ
DLQ_URL=$(terraform output -raw sqs_employee_queue_url | sed 's/-queue/-queue-dlq/')
aws sqs receive-message --queue-url $DLQ_URL
```

### Pagos no se procesan

**Síntoma**: EstadoPago se queda en "ListoParaPagar"

**Solución**:
1. Verificar que DynamoDB Streams esté habilitado
2. Confirmar que Lambda Bank Payment tiene event source mapping
3. Revisar filtro de eventos en el stream

```bash
# Verificar Streams
TABLE=$(terraform output -raw dynamodb_payroll_table_name)
aws dynamodb describe-table --table-name $TABLE | jq '.Table.StreamSpecification'

# Ver event source mappings
aws lambda list-event-source-mappings \
  --function-name $(terraform output -json lambda_function_names | jq -r '.bank_payment')
```

**Más soluciones**: Ver [Guía Completa →](README-PAYROLL.md#troubleshooting)

---

## �🚀 Mejoras Futuras

### Features Planeados
- [ ] Dashboard de CloudWatch para visualización en tiempo real
- [ ] Generación de reportes PDF por empleado
- [ ] API Gateway para consultas on-demand
- [ ] Notificaciones SNS para errores críticos
- [ ] Step Functions para orquestación más robusta

### Optimizaciones Técnicas
- [ ] Lambda Layers para dependencias compartidas
- [ ] X-Ray para tracing distribuido
- [ ] Multi-región deployment para HA
- [ ] Aurora Global Database para replicación
- [ ] EventBridge Archive para replay de eventos

---

## 🤝 Contribuciones

Las contribuciones son bienvenidas! Por favor:

1. Fork el repositorio
2. Crea una rama feature (`git checkout -b feature/nueva-funcionalidad`)
3. Commit tus cambios (`git commit -am 'Agrega nueva funcionalidad'`)
4. Push a la rama (`git push origin feature/nueva-funcionalidad`)
5. Abre un Pull Request

---

## 📄 Licencia

Este proyecto está bajo la licencia MIT. Ver archivo `LICENSE` para más detalles.

---

## 📧 Soporte

- **Documentación**: Ver carpeta `docs/`
- **Issues**: Abrir un issue en GitHub
- **Preguntas**: Ver sección de Troubleshooting

---

## 🌟 Características Destacadas

- ✅ **100% Serverless** - Sin servidores que gestionar
- ✅ **Escalable** - Procesa de 10 a 100,000 empleados
- ✅ **Resiliente** - DLQ y retry policies
- ✅ **Auditable** - Todos los cambios en DynamoDB
- ✅ **Económico** - ~$0.05 por 1,000 empleados
- ✅ **Infraestructura como Código** - 100% Terraform
- ✅ **Bien Documentado** - Guías completas y ejemplos

---

## 🎓 Aprende Más

### Conceptos AWS Implementados

- **Event-Driven Architecture**: EventBridge + Lambda
- **Serverless Computing**: Lambda functions
- **Stream Processing**: DynamoDB Streams
- **Message Queuing**: SQS + DLQ
- **Infrastructure as Code**: Terraform modules
- **VPC Networking**: Private subnets, NAT, endpoints
- **Database**: RDS PostgreSQL + DynamoDB

### Recursos Adicionales

- [AWS Lambda Best Practices](https://docs.aws.amazon.com/lambda/latest/dg/best-practices.html)
- [DynamoDB Streams](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/Streams.html)
- [EventBridge Patterns](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-event-patterns.html)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)

---

**Última actualización**: 2024-01-20  
**Versión**: 1.0.0  
**Autor**: AWS Terraform Project Team

---

<div align="center">
  <strong>Construido con ❤️ usando AWS y Terraform</strong>
</div>

- [Terraform](https://www.terraform.io/downloads.html) >= 1.0
- [AWS CLI](https://aws.amazon.com/cli/) configurado con credenciales
- Cuenta de AWS con permisos adecuados
- Node.js y npm (para empaquetar las funciones Lambda)

## 📝 Configuración Inicial

### 1. Clonar el Repositorio

```bash
git clone <repository-url>
cd aws-terraform-project
```

### 2. Configurar Variables

Edita `environments/dev/terraform.tfvars` con tus valores:

```hcl
aws_region = "us-east-1"
environment = "dev"
project_name = "mi-proyecto"

# VPC Configuration
vpc_cidr = "10.0.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs = ["10.0.101.0/24", "10.0.102.0/24"]
private_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]

# RDS Configuration
rds_instance_class = "db.t3.micro"
rds_database_name = "appdb"
rds_master_username = "admin"
```

### 3. Configurar Contraseña de RDS

**Opción 1**: Variable de entorno (Recomendado)
```bash
export TF_VAR_rds_master_password="YourSecurePassword123!"
```

**Opción 2**: AWS Secrets Manager (Producción)
```bash
aws secretsmanager create-secret \
    --name /dev/rds/master-password \
    --secret-string "YourSecurePassword123!"
```

### 4. Instalar Dependencias de Lambda

```bash
cd lambda-functions/function1 && npm install && cd ../..
cd lambda-functions/function2 && npm install && cd ../..
cd lambda-functions/function3 && npm install && cd ../..
```

## 🔧 Despliegue

### Ambiente de Desarrollo

```bash
cd environments/dev

# Inicializar Terraform
terraform init

# Ver el plan de ejecución
terraform plan

# Aplicar los cambios
terraform apply

# Confirmar con 'yes'
```

### Verificar el Despliegue

```bash
# Ver outputs
terraform output

# Verificar recursos creados
aws lambda list-functions --query 'Functions[?starts_with(FunctionName, `aws-architecture-dev`)]'
aws dynamodb list-tables
aws s3 ls | grep aws-architecture-dev
```

## 🧪 Pruebas

### Probar el Flujo Completo

1. **Generar un evento RDS** (esto se hace automáticamente cuando hay cambios en RDS)

2. **Enviar un evento de prueba a EventBridge**:
```bash
aws events put-events \
    --entries '[{
        "Source": "custom.rds.processor",
        "DetailType": "RDS Event Processed",
        "Detail": "{\"test\": \"data\"}"
    }]'
```

3. **Verificar logs de Lambda**:
```bash
aws logs tail /aws/lambda/aws-architecture-dev-rds-processor --follow
aws logs tail /aws/lambda/aws-architecture-dev-eventbridge-router --follow
aws logs tail /aws/lambda/aws-architecture-dev-sqs-processor --follow
```

4. **Verificar datos en DynamoDB**:
```bash
aws dynamodb scan --table-name aws-architecture-dev-table
```

5. **Verificar archivos en S3**:
```bash
aws s3 ls s3://aws-architecture-dev-data-bucket/processed/ --recursive
```

## 📊 Monitoreo

### CloudWatch Dashboards

Los logs de todas las funciones Lambda están disponibles en CloudWatch:
- `/aws/lambda/aws-architecture-dev-rds-processor`
- `/aws/lambda/aws-architecture-dev-eventbridge-router`
- `/aws/lambda/aws-architecture-dev-sqs-processor`

### Métricas Importantes

- Lambda invocations, errors, duration
- SQS messages sent/received, age of oldest message
- DynamoDB consumed capacity
- RDS CPU utilization, connections

## 🔒 Seguridad

- ✅ VPC privada para funciones Lambda
- ✅ VPC Endpoints para DynamoDB y S3 (sin tráfico por internet)
- ✅ Encriptación en reposo para S3, DynamoDB, y RDS
- ✅ Security Groups restrictivos
- ✅ IAM roles con permisos mínimos necesarios
- ✅ Secrets Manager para credenciales sensibles

## 💰 Costos

Estimación de costos mensuales para el ambiente dev (uso ligero):

- Lambda: ~$0-5 (Free tier: 1M requests/mes)
- DynamoDB: ~$0-5 (Free tier: 25 GB storage)
- S3: ~$0-5 (Free tier: 5 GB storage)
- RDS db.t3.micro: ~$15-20
- NAT Gateway: ~$32
- VPC Endpoints: ~$7-15
- **Total estimado: ~$60-85/mes**

## 🧹 Limpieza

Para destruir todos los recursos:

```bash
cd environments/dev
terraform destroy

# Confirmar con 'yes'
```

**⚠️ Advertencia**: Esto eliminará todos los recursos incluyendo datos en DynamoDB, S3 y RDS.

## 🛠️ Troubleshooting

### Lambda timeout en VPC

Si las funciones Lambda en VPC tienen timeout:
- Verificar que el NAT Gateway esté funcionando
- Verificar que los VPC Endpoints estén configurados correctamente
- Aumentar el timeout de Lambda si es necesario

### RDS no genera eventos

- Verificar que las notificaciones de eventos de RDS estén habilitadas
- Verificar que la regla de EventBridge esté activa
- Revisar los logs de CloudWatch

### SQS no recibe mensajes

- Verificar la política de la cola SQS
- Verificar que EventBridge tenga permisos para enviar mensajes
- Revisar los logs de Lambda Function 2

## 📚 Recursos Adicionales

- [Terraform AWS Provider Documentation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS Lambda Developer Guide](https://docs.aws.amazon.com/lambda/)
- [Amazon EventBridge User Guide](https://docs.aws.amazon.com/eventbridge/)
- [AWS VPC User Guide](https://docs.aws.amazon.com/vpc/)

## 🤝 Contribuciones

Las contribuciones son bienvenidas. Por favor:

1. Fork el repositorio
2. Crea una rama feature (`git checkout -b feature/amazing-feature`)
3. Commit tus cambios (`git commit -m 'Add amazing feature'`)
4. Push a la rama (`git push origin feature/amazing-feature`)
5. Abre un Pull Request

## 📄 Licencia

Este proyecto está bajo la Licencia MIT - ver el archivo LICENSE para más detalles.

## 👤 Autor

Tu Nombre - [@tu_twitter](https://twitter.com/tu_twitter)

---

**⭐ Si este proyecto te fue útil, por favor dale una estrella en GitHub!**
