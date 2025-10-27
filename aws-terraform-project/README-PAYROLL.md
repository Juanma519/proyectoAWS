# Sistema de Procesamiento de Nómina AWS - Terraform

Sistema automatizado de procesamiento de nómina mensual construido con servicios serverless de AWS y gestionado con Terraform.

## 📋 Descripción General

Este proyecto implementa un sistema completo de procesamiento de nómina que:
- **Extrae** datos de empleados desde una base de datos RDS PostgreSQL
- **Calcula** nóminas aplicando reglas fiscales almacenadas en S3
- **Procesa** pagos mediante una API bancaria simulada (FakeAPI)
- **Actualiza** estados de pago en DynamoDB
- **Programa** ejecución automática el día 1 de cada mes a medianoche

## 🏗️ Arquitectura

```
EventBridge (Cron)  →  Lambda 1 (Extractor)  →  SQS  →  Lambda 2 (Calculator)  →  DynamoDB
                              ↓                                    ↓                    ↓
                            RDS                                  S3                  Streams
                       (Empleados)                          (Tax Rules)                ↓
                                                                              Lambda 3 (Bank Payment)
                                                                                        ↓
                                                                                  FakeAPI Bank
                                                                                        ↓
                                                                                   DynamoDB
                                                                               (Update Status)
```

### Componentes Principales

1. **EventBridge**: Programador mensual (`cron(0 0 1 * ? *)`)
2. **Lambda Employee Extractor**: Consulta empleados activos en RDS y envía a SQS
3. **SQS Queue**: Cola de empleados para procesamiento
4. **Lambda Payroll Calculator**: Calcula nómina usando reglas fiscales de S3
5. **DynamoDB**: Almacena registros de nómina con Streams habilitado
6. **Lambda Bank Payment**: Procesa pagos cuando `EstadoPago = ListoParaPagar`
7. **S3**: Almacena reglas fiscales (tax-rules.json)
8. **RDS PostgreSQL**: Base de datos de empleados

## 📊 Esquema de Datos

### DynamoDB - Tabla de Nómina
```
PK: EmpleadoID (String)         # ID único del empleado
SK: PAYROLL#YYYY-MM (String)    # Período de nómina
---
Nombre: String
Apellido: String
SalarioBase: Number
Bonificacion: Number
SalarioBruto: Number
ImpuestoRenta: Number
SeguridadSocial: Number
TotalDeducciones: Number
SalarioNeto: Number
EstadoPago: String              # PendienteCalculo | ListoParaPagar | Pagado | Fallido
CuentaBancaria: String
TransactionID: String
FechaProcesamiento: String
```

### RDS - Tabla empleados
```sql
CREATE TABLE empleados (
    empleado_id SERIAL PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    apellido VARCHAR(100) NOT NULL,
    cuenta_bancaria VARCHAR(50) NOT NULL,
    salario_base DECIMAL(10, 2) NOT NULL,
    bonificacion DECIMAL(10, 2) DEFAULT 0.00,
    activo BOOLEAN DEFAULT TRUE,
    departamento VARCHAR(100),
    puesto VARCHAR(100)
);
```

## 🚀 Inicio Rápido

### Prerequisitos

- [Terraform](https://www.terraform.io/downloads.html) >= 1.0
- [AWS CLI](https://aws.amazon.com/cli/) configurado
- Credenciales de AWS con permisos adecuados
- [jq](https://stedolan.github.io/jq/) para procesamiento de JSON
- [PostgreSQL client](https://www.postgresql.org/download/) (psql)

### Instalación

1. **Clonar el repositorio**
   ```bash
   git clone <repository-url>
   cd aws-terraform-project
   ```

2. **Configurar variables de entorno**
   ```bash
   cd environments/dev
   cp terraform.tfvars.example terraform.tfvars
   # Editar terraform.tfvars con tus configuraciones
   ```

3. **Inicializar Terraform**
   ```bash
   terraform init
   ```

4. **Desplegar infraestructura**
   ```bash
   terraform plan
   terraform apply
   ```

5. **Inicializar base de datos RDS**
   ```bash
   # Obtener endpoint de RDS
   RDS_ENDPOINT=$(terraform output -raw rds_endpoint)
   
   # Ejecutar script de inicialización
   psql -h $RDS_ENDPOINT -U admin -d appdb -f ../../scripts/init-rds.sql
   ```

6. **Verificar reglas fiscales en S3**
   ```bash
   BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name)
   aws s3 ls s3://$BUCKET/tax-rules.json
   ```

## 🧪 Pruebas

### Prueba Manual del Flujo Completo
```bash
./scripts/test-payroll-flow.sh
```

### Pruebas Individuales

1. **Trigger manual de nómina**
   ```bash
   LAMBDA_NAME=$(terraform output -json lambda_function_names | jq -r '.employee_extractor')
   aws lambda invoke --function-name $LAMBDA_NAME --payload '{}' output.json
   ```

2. **Verificar mensajes en SQS**
   ```bash
   QUEUE_URL=$(terraform output -raw sqs_employee_queue_url)
   aws sqs receive-message --queue-url $QUEUE_URL
   ```

3. **Consultar registros de nómina**
   ```bash
   TABLE_NAME=$(terraform output -raw dynamodb_payroll_table_name)
   aws dynamodb scan --table-name $TABLE_NAME --max-items 5
   ```

4. **Ver logs de Lambda**
   ```bash
   aws logs tail /aws/lambda/<function-name> --follow
   ```

## 📁 Estructura del Proyecto

```
.
├── environments/
│   └── dev/
│       ├── main.tf              # Configuración principal del ambiente
│       ├── variables.tf         # Variables del ambiente
│       ├── outputs.tf           # Outputs del ambiente
│       └── terraform.tfvars     # Valores de variables (gitignored)
├── modules/
│   ├── vpc/                     # Módulo VPC
│   ├── lambda/                  # Módulo Lambda
│   ├── dynamodb/                # Módulo DynamoDB
│   ├── s3/                      # Módulo S3
│   ├── sqs/                     # Módulo SQS
│   ├── rds/                     # Módulo RDS
│   └── eventbridge/             # Módulo EventBridge
├── lambda-functions/
│   ├── function1/               # Employee Data Extractor
│   ├── function2/               # Payroll Calculator
│   └── function3/               # Bank Payment Processor
├── payroll-rules/
│   └── tax-rules.json           # Reglas fiscales y de cálculo
├── scripts/
│   ├── deploy.sh                # Script de despliegue
│   ├── destroy.sh               # Script de destrucción
│   ├── init-rds.sql             # Inicialización de base de datos
│   └── test-payroll-flow.sh     # Pruebas del flujo completo
└── README.md
```

## 💰 Reglas Fiscales

Las reglas fiscales se almacenan en `payroll-rules/tax-rules.json`:

### Tramos Impositivos (Progressive Tax)
- $0 - $2,000: 5%
- $2,001 - $4,000: 10%
- $4,001 - $6,000: 15%
- $6,001 - $10,000: 20%
- $10,001+: 25%

### Deducciones
- **Seguridad Social**: 6.5% del salario bruto
- **Seguro de Salud**: $150/mes
- **Plan de Retiro**: $200/mes

### Bonificaciones
- **Desempeño**: 5% del salario base
- **Antigüedad**: $100 por año de servicio
- **Festivos**: $300

## 🔄 Flujo de Procesamiento

1. **Trigger Mensual (Day 1 @ 00:00 UTC)**
   - EventBridge dispara Lambda Employee Extractor

2. **Extracción de Empleados**
   - Lambda consulta RDS para empleados activos
   - Envía cada empleado a SQS con metadata del mes

3. **Cálculo de Nómina**
   - Lambda Payroll Calculator consume mensajes de SQS
   - Obtiene reglas fiscales de S3 (con caché de 5 minutos)
   - Calcula salario neto aplicando impuestos y deducciones
   - Guarda en DynamoDB con `EstadoPago = ListoParaPagar`

4. **Procesamiento de Pagos**
   - DynamoDB Stream dispara Lambda Bank Payment
   - Lambda llama a FakeAPI Bank (80% éxito, 20% fallo simulado)
   - Actualiza `EstadoPago` a `Pagado` o `Fallido`
   - Registra `TransactionID`

## 📊 Monitoreo

### CloudWatch Logs
```bash
# Lambda Extractor
aws logs tail /aws/lambda/<env>-employee-extractor --follow

# Lambda Calculator
aws logs tail /aws/lambda/<env>-payroll-calculator --follow

# Lambda Payment
aws logs tail /aws/lambda/<env>-bank-payment --follow
```

### Métricas
- **Lambda Invocations**: Número de invocaciones por función
- **Lambda Errors**: Errores durante ejecución
- **SQS Messages**: Mensajes en cola
- **DynamoDB Read/Write Capacity**: Uso de capacidad

### Alarmas Recomendadas
- Lambda errors > 5% en 5 minutos
- SQS DLQ messages > 0
- DynamoDB throttled requests > 0

## 🔐 Seguridad

- ✅ VPC privada para Lambdas con acceso a RDS
- ✅ VPC Endpoints para S3 y DynamoDB (sin internet)
- ✅ Secrets Manager para credenciales RDS
- ✅ Encriptación en reposo (DynamoDB, S3, RDS)
- ✅ Políticas IAM de mínimo privilegio
- ✅ Security Groups restrictivos

## 💰 Costos Estimados

**Ambiente Dev (mensual):**
- RDS db.t3.micro: ~$15
- Lambda (3 funciones, 1 ejecución/mes): <$1
- DynamoDB (PAY_PER_REQUEST): ~$1
- S3: <$1
- VPC NAT Gateway: ~$32
- **Total: ~$50/mes**

**Optimizaciones:**
- Usar RDS Aurora Serverless v2 para dev
- Remover NAT Gateway si no se necesita internet
- Usar VPC Endpoints para reducir costos de transferencia

## 🛠️ Mantenimiento

### Actualizar Reglas Fiscales
```bash
# Editar payroll-rules/tax-rules.json
# Subir a S3
BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name)
aws s3 cp payroll-rules/tax-rules.json s3://$BUCKET/tax-rules.json

# El caché en Lambda se renueva automáticamente cada 5 minutos
```

### Agregar Empleados
```bash
# Conectar a RDS
psql -h <rds-endpoint> -U admin -d appdb

# Insertar nuevo empleado
INSERT INTO empleados (nombre, apellido, cuenta_bancaria, salario_base, bonificacion, departamento, puesto)
VALUES ('Juan', 'Pérez', 'ACC-1001', 3500.00, 500.00, 'Tecnología', 'Desarrollador');
```

### Cambiar Horario de Nómina
```bash
# Editar environments/dev/main.tf
# Buscar: schedule_expression = "cron(0 0 1 * ? *)"
# Modificar expresión cron
# Aplicar cambios
terraform apply
```

## 🐛 Troubleshooting

### Lambda no puede acceder a RDS
- ✅ Verificar Security Groups
- ✅ Confirmar que Lambda está en la misma VPC
- ✅ Revisar credenciales en Secrets Manager

### Mensajes quedan en DLQ
- ✅ Revisar logs de Lambda Calculator
- ✅ Verificar formato de mensajes en SQS
- ✅ Confirmar reglas fiscales en S3

### Pagos no se procesan
- ✅ Verificar que DynamoDB Streams está habilitado
- ✅ Confirmar filtro de eventos en Lambda
- ✅ Revisar logs de Lambda Bank Payment

## 📚 Referencias

- [AWS Lambda Developer Guide](https://docs.aws.amazon.com/lambda/)
- [DynamoDB Streams](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/Streams.html)
- [EventBridge Scheduler](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-create-rule-schedule.html)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)

## 📄 Licencia

MIT License - Ver archivo LICENSE para detalles

## 👥 Contribuciones

Las contribuciones son bienvenidas. Por favor:
1. Fork el repositorio
2. Crea una rama feature (`git checkout -b feature/nueva-funcionalidad`)
3. Commit tus cambios (`git commit -am 'Agrega nueva funcionalidad'`)
4. Push a la rama (`git push origin feature/nueva-funcionalidad`)
5. Abre un Pull Request

## 📧 Contacto

Para preguntas o soporte, por favor abre un issue en el repositorio.

---

**Nota**: Este es un proyecto de demostración. Para producción, considera agregar:
- Multi-región deployment
- Disaster recovery procedures
- Comprehensive error handling
- Audit logging
- Compliance requirements (SOC2, GDPR, etc.)
