# Arquitectura del Sistema de Procesamiento de Nómina

## Flujo de Datos Detallado

### 1️⃣ Programación Mensual
```
EventBridge Rule
  Schedule: cron(0 0 1 * ? *)
  Target: Lambda Employee Extractor
  Payload: { "month": "YYYY-MM" }
```

### 2️⃣ Extracción de Empleados
```sql
SELECT 
  empleado_id,
  nombre,
  apellido,
  cuenta_bancaria,
  salario_base,
  bonificacion
FROM empleados
WHERE activo = TRUE
```

↓ SQS Message Format:
```json
{
  "empleadoId": "EMP001",
  "nombre": "Juan",
  "apellido": "Pérez",
  "cuentaBancaria": "ACC-1001",
  "salarioBase": 3500.00,
  "bonificacion": 500.00,
  "mesProcesamiento": "2024-01"
}
```

### 3️⃣ Cálculo de Nómina
```javascript
// Tax Rules from S3 (cached 5 minutes)
const rules = await getTaxRules(); // S3: tax-rules.json

// Calculate
const salarioBruto = salarioBase + bonificacion;
const impuestoRenta = calculateProgressiveTax(salarioBruto, rules.taxBrackets);
const seguridadSocial = salarioBruto * rules.socialSecurityRate;
const totalDeducciones = impuestoRenta + seguridadSocial;
const salarioNeto = salarioBruto - totalDeducciones;
```

↓ DynamoDB Record:
```json
{
  "EmpleadoID": "EMP001",
  "SK": "PAYROLL#2024-01",
  "Nombre": "Juan",
  "Apellido": "Pérez",
  "SalarioBase": 3500.00,
  "Bonificacion": 500.00,
  "SalarioBruto": 4000.00,
  "ImpuestoRenta": 350.00,
  "SeguridadSocial": 260.00,
  "SalarioNeto": 3390.00,
  "EstadoPago": "ListoParaPagar",
  "CuentaBancaria": "ACC-1001",
  "FechaProcesamiento": "2024-01-01T00:05:23Z"
}
```

### 4️⃣ Procesamiento de Pagos
```javascript
// DynamoDB Stream Event
{
  eventName: "INSERT",
  dynamodb: {
    NewImage: {
      EstadoPago: { S: "ListoParaPagar" },
      SalarioNeto: { N: "3390.00" },
      CuentaBancaria: { S: "ACC-1001" }
    }
  }
}

// Call Bank API
const response = await fetch('https://api.fakebank.com/payments', {
  method: 'POST',
  body: JSON.stringify({
    accountNumber: 'ACC-1001',
    amount: 3390.00,
    reference: 'PAYROLL#2024-01#EMP001'
  })
});

// Update Status
if (response.ok) {
  updateStatus('Pagado', response.transactionId);
} else {
  updateStatus('Fallido', response.error);
}
```

## Componentes de Seguridad

### IAM Roles y Políticas

#### Lambda Employee Extractor
```json
{
  "Effect": "Allow",
  "Action": [
    "rds-data:ExecuteStatement",
    "secretsmanager:GetSecretValue",
    "sqs:SendMessage"
  ],
  "Resource": [
    "arn:aws:rds:*:*:cluster:*",
    "arn:aws:secretsmanager:*:*:secret:*",
    "arn:aws:sqs:*:*:employee-queue"
  ]
}
```

#### Lambda Payroll Calculator
```json
{
  "Effect": "Allow",
  "Action": [
    "sqs:ReceiveMessage",
    "sqs:DeleteMessage",
    "s3:GetObject",
    "dynamodb:PutItem",
    "dynamodb:UpdateItem"
  ],
  "Resource": [
    "arn:aws:sqs:*:*:employee-queue",
    "arn:aws:s3:::payroll-rules/*",
    "arn:aws:dynamodb:*:*:table/payroll"
  ]
}
```

#### Lambda Bank Payment
```json
{
  "Effect": "Allow",
  "Action": [
    "dynamodb:GetItem",
    "dynamodb:UpdateItem",
    "dynamodb:GetRecords",
    "dynamodb:DescribeStream"
  ],
  "Resource": [
    "arn:aws:dynamodb:*:*:table/payroll",
    "arn:aws:dynamodb:*:*:table/payroll/stream/*"
  ]
}
```

### Security Groups

**Lambda Security Group**
- Egress: All traffic to RDS Security Group
- Egress: HTTPS to Internet (via NAT)

**RDS Security Group**
- Ingress: PostgreSQL (5432) from Lambda Security Group
- Egress: None

## Escalabilidad y Rendimiento

### Concurrencia
- **Lambda Employee Extractor**: Reserved concurrency = 5
- **Lambda Payroll Calculator**: Reserved concurrency = 10
- **Lambda Bank Payment**: Reserved concurrency = 5

### Throttling
- **SQS Batch Size**: 10 messages
- **DynamoDB Streams Batch Size**: 10 records
- **Lambda Timeout**: 300s (Extractor/Calculator), 60s (Payment)

### Caching
- **Tax Rules**: In-memory cache, 5-minute TTL
- **RDS Connection Pool**: Reuse connections across invocations

## Monitoreo y Alarmas

```yaml
Alarms:
  - Name: HighLambdaErrors
    Metric: Errors
    Threshold: 5% in 5 minutes
    
  - Name: SQS_DLQ_Messages
    Metric: ApproximateNumberOfMessagesVisible
    Threshold: > 0
    
  - Name: DynamoDB_Throttles
    Metric: UserErrors
    Threshold: > 10 in 5 minutes
    
  - Name: RDS_HighCPU
    Metric: CPUUtilization
    Threshold: > 80% for 10 minutes
```

## Estimaciones de Capacidad

### Escenario: 1,000 Empleados

**Tiempo de Procesamiento:**
- Extracción: ~2 minutos (500 empleados/minuto)
- Cálculo: ~5 minutos (200 empleados/minuto)
- Pago: ~3 minutos (300 pagos/minuto)
- **Total: ~10 minutos**

**Costos por Ejecución:**
- Lambda: $0.02
- SQS: $0.001
- DynamoDB: $0.03
- **Total: ~$0.05 por nómina mensual**

### Escenario: 10,000 Empleados

**Tiempo de Procesamiento:**
- Extracción: ~20 minutos
- Cálculo: ~50 minutos
- Pago: ~30 minutos
- **Total: ~1.5 horas**

**Costos por Ejecución:**
- Lambda: $0.20
- SQS: $0.01
- DynamoDB: $0.30
- **Total: ~$0.51 por nómina mensual**

## Disaster Recovery

### Backup Strategy
- **RDS**: Automated backups, 7-day retention
- **DynamoDB**: Point-in-time recovery enabled
- **S3**: Versioning enabled

### Recovery Objectives
- **RPO (Recovery Point Objective)**: 1 hour
- **RTO (Recovery Time Objective)**: 4 hours

### Failover Procedures
1. Detect failure via CloudWatch Alarms
2. Verify backup integrity
3. Restore RDS from snapshot
4. Restore DynamoDB from PITR
5. Redeploy Lambda functions
6. Test end-to-end flow

## Optimizaciones Futuras

1. **Multi-región deployment** para alta disponibilidad
2. **Step Functions** para orquestación más robusta
3. **EventBridge Archive** para auditoría completa
4. **Lambda Layers** para dependencias compartidas
5. **DynamoDB Global Tables** para replicación
