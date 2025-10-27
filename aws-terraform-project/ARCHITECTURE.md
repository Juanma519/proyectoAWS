# Arquitectura Event-Driven en AWS

## Diagrama de Flujo

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AWS Cloud                                       │
│                                                                              │
│  ┌──────────┐                                                                │
│  │ FakeAPI  │──────────┐                                                     │
│  │   Bank   │          │                                                     │
│  └──────────┘          │                                                     │
│                        ▼                                                     │
│                  ┌───────────┐                                               │
│                  │ DynamoDB  │◄──────────────────┐                           │
│                  └───────────┘                   │                           │
│                                                   │                           │
│  ┌──────────┐       ┌─────────────┐             │                           │
│  │   RDS    │──────►│ EventBridge │             │                           │
│  │          │       │   Rule 1    │             │                           │
│  └──────────┘       └──────┬──────┘             │                           │
│                            │                     │                           │
│                            ▼                     │                           │
│                     ┌─────────────┐              │                           │
│                     │  Lambda F1  │              │                           │
│                     │ RDS Event   │              │                           │
│                     │  Processor  │              │                           │
│                     └──────┬──────┘              │                           │
│                            │                     │                           │
│                            ▼                     │                           │
│                     ┌─────────────┐              │                           │
│                     │ EventBridge │              │                           │
│                     │   Rule 2    │              │                           │
│                     └──────┬──────┘              │                           │
│                            │                     │                           │
│                 ┌──────────┴─────────┐           │                           │
│                 ▼                    ▼           │                           │
│          ┌─────────────┐      ┌───────────┐     │                           │
│          │  Lambda F2  │      │    SQS    │     │                           │
│          │ EventBridge │      │   Queue   │     │                           │
│          │   Router    │      └─────┬─────┘     │                           │
│          └──────┬──────┘            │           │                           │
│                 │                   │           │                           │
│                 └──────────┬────────┘           │                           │
│                            ▼                     │                           │
│          ┌─────────────────────────────┐        │                           │
│          │         VPC Endpoint        │        │                           │
│          │  ┌─────────────────────┐   │        │                           │
│          │  │    Lambda F3 (x3)   │───┼────────┘                           │
│          │  │  SQS Message        │   │                                    │
│          │  │   Processor         │   │                                    │
│          │  └──────────┬──────────┘   │                                    │
│          │             │              │                                    │
│          │    ┌────────┴────────┐     │                                    │
│          │    ▼                 ▼     │                                    │
│          │ ┌────────┐      ┌──────┐  │                                    │
│          │ │   S3   │      │ DDB  │  │                                    │
│          │ └────────┘      └──────┘  │                                    │
│          └─────────────────────────────┘                                    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Flujo de Eventos

### 1. RDS Event Trigger
```
RDS Event
  ↓
EventBridge Rule 1 (captura eventos de RDS)
  ↓
Lambda Function 1 (RDS Event Processor)
  ↓
EventBridge (custom event)
```

### 2. EventBridge Processing
```
EventBridge Custom Event
  ↓
EventBridge Rule 2 (captura eventos personalizados)
  ├─→ Lambda Function 2 (EventBridge Router)
  │     ↓
  │   SQS Queue
  │
  └─→ SQS Queue (direct)
```

### 3. SQS Processing
```
SQS Queue
  ↓
Lambda Function 3 (SQS Processor) - dentro de VPC
  ├─→ DynamoDB (guarda evento procesado)
  └─→ S3 (guarda archivo JSON)
```

## Componentes Detallados

### Lambda Function 1: RDS Event Processor
- **Trigger**: EventBridge (RDS events)
- **Runtime**: Node.js 18.x
- **Memory**: 256 MB
- **Timeout**: 60 segundos
- **Acciones**:
  - Recibe eventos de RDS
  - Procesa y transforma el evento
  - Envía evento personalizado a EventBridge

### Lambda Function 2: EventBridge Router
- **Trigger**: EventBridge (custom events)
- **Runtime**: Node.js 18.x
- **Memory**: 256 MB
- **Timeout**: 60 segundos
- **Acciones**:
  - Recibe eventos de EventBridge
  - Transforma el mensaje
  - Envía mensaje a SQS

### Lambda Function 3: SQS Processor
- **Trigger**: SQS Queue
- **Runtime**: Node.js 18.x
- **Memory**: 512 MB
- **Timeout**: 300 segundos
- **VPC**: Sí (subnets privadas)
- **Acciones**:
  - Procesa mensajes de SQS en batch (hasta 10)
  - Guarda datos en DynamoDB
  - Guarda archivos en S3
  - Usa VPC Endpoints para acceso privado

### VPC Configuration
- **CIDR**: 10.0.0.0/16
- **Subnets Públicas**: 10.0.101.0/24, 10.0.102.0/24
- **Subnets Privadas**: 10.0.1.0/24, 10.0.2.0/24
- **NAT Gateway**: 1 (en subnet pública)
- **VPC Endpoints**:
  - S3 Gateway Endpoint
  - DynamoDB Gateway Endpoint

### Security Groups

#### Lambda Security Group
```
Egress:
  - All traffic → 0.0.0.0/0
```

#### RDS Security Group
```
Ingress:
  - PostgreSQL (5432) ← Lambda Security Group
Egress:
  - All traffic → 0.0.0.0/0
```

## Permisos IAM

### Lambda Function 1
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["events:PutEvents"],
      "Resource": "*"
    }
  ]
}
```

### Lambda Function 2
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "sqs:SendMessage",
        "sqs:GetQueueAttributes"
      ],
      "Resource": "arn:aws:sqs:*:*:*-queue"
    }
  ]
}
```

### Lambda Function 3
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:PutItem",
        "dynamodb:GetItem",
        "dynamodb:UpdateItem"
      ],
      "Resource": "arn:aws:dynamodb:*:*:table/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:GetObject"
      ],
      "Resource": "arn:aws:s3:::*/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes"
      ],
      "Resource": "arn:aws:sqs:*:*:*-queue"
    }
  ]
}
```

## Monitoreo y Alarmas

### CloudWatch Metrics
- Lambda Invocations
- Lambda Errors
- Lambda Duration
- SQS ApproximateNumberOfMessagesVisible
- SQS ApproximateAgeOfOldestMessage
- DynamoDB ConsumedReadCapacityUnits
- DynamoDB ConsumedWriteCapacityUnits

### CloudWatch Alarms (Recomendadas)
1. Lambda Error Rate > 5%
2. SQS Age of Oldest Message > 5 minutos
3. Lambda Duration > 80% del timeout
4. RDS CPU Utilization > 80%

## Costos Mensuales Estimados

| Servicio | Configuración | Costo Estimado |
|----------|---------------|----------------|
| Lambda | 1M invocaciones, 256-512 MB | $0-5 (Free Tier) |
| DynamoDB | 25 GB, PAY_PER_REQUEST | $0-5 (Free Tier) |
| S3 | 5 GB storage | $0-5 (Free Tier) |
| SQS | 1M requests | $0-1 (Free Tier) |
| RDS | db.t3.micro PostgreSQL | $15-20 |
| NAT Gateway | 1 NAT | $32 |
| VPC Endpoints | 2 endpoints | $7-15 |
| EventBridge | 5M events | $0-5 (Free Tier) |
| CloudWatch Logs | 5 GB logs | $0-3 |
| **Total** | | **~$60-90/mes** |

## Escalabilidad

### Concurrencia Lambda
- Lambda F1: 10 ejecuciones concurrentes
- Lambda F2: 10 ejecuciones concurrentes
- Lambda F3: 5 ejecuciones concurrentes por subnet

### SQS Throughput
- Standard Queue: ilimitado
- Batch Size: 10 mensajes por invocación
- Visibility Timeout: 300 segundos

### DynamoDB
- Modo: PAY_PER_REQUEST (auto-scaling)
- Capacidad: hasta 40,000 RCU y WCU

## Disaster Recovery

### Backups
- **RDS**: Automated backups (7 días retention)
- **DynamoDB**: Point-in-time recovery habilitado
- **S3**: Versioning habilitado

### Recovery Time Objective (RTO)
- Lambda: < 1 minuto
- SQS: < 1 minuto
- DynamoDB: < 1 minuto
- RDS: 5-10 minutos (desde snapshot)

### Recovery Point Objective (RPO)
- RDS: 5 minutos (automated backup)
- DynamoDB: segundos (PITR)
- S3: 0 (versioning)
