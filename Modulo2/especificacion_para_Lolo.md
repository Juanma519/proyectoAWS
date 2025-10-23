# Especificación de la infraestructura

Si no se agregan o no se especifica una caracteristica es porque se usa la Default.

## SQS

### Queue

- Tipo: Standard
- Visibility timeout : 30 Seconds
- Message retention period : 4 Days

### Access Policy

En Academy no me deja poner bien los roles, asi que hay que configurarlo a parte.

- Define who can send messages to the queue: roles
- Define who can receive messages from the queue: roles

### Tags

- project: ejecucionSalarios
- type: standard
- aplicacion: pagoSueldo
- region: us-east-1

## Lambda: processSQSBatch

### Basic

Runtime: python3.12
Architecture: x86_64

### Execution Role

Role: recivirSQS, getObject S3, insert and read DynamoDB

### Aditional Configuration

VPC: Enable -> Seleccionar una con VPC Endpoints para conectarse a S3 y DynamoDb

### Tags

- project: ejecucionSalarios
- aplicacion: pagoSueldo
- region: us-east-1

### Layer:

AWS Layer: AWSSDKPandas-Python312
Version: 19

### Trigger: SQS

![Texto alternativo](image/especificacionLambdaSQSTrigger.png)

### Trigger : SQS : Tags

- project: ejecucionSalarios
- aplicacion: pagoSueldo

## Bucket

Bucket Type: General purpose
![Texto alternativo](image/especificacionS3.png)

## Lambda : InsertSalarioDataLayer

### Basic

Runtime: python3.12
Architecture: x86_64

### Execution Role

Role: recivirSQS, getObject S3, insert and read DynamoDB

### Aditional Configuration

VPC: Enable -> Seleccionar una con VPC Endpoints para conectarse a S3 y DynamoDb

### Tags

- project: ejecucionSalarios
- aplicacion: pagoSueldo
- region: us-east-1
