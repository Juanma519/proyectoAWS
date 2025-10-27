import os
import json
import boto3
from datetime import datetime, timezone, timedelta
from decimal import Decimal

dynamo_table_name = os.environ['SalaryTable']

dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(dynamo_table_name)

utc_minus_3 = timezone(timedelta(hours=-3))

def lambda_handler(event, context):
    if isinstance(event, str):
        event = json.loads(event)
    elif isinstance(event, dict) and 'body' in event:
        event = json.loads(event['body'])

    print(f"Recibidos {len(event)} empleados")

    ahora_uy = datetime.now(utc_minus_3).isoformat()

    with table.batch_writer() as batch:
        for empleado in event:
            emp_id = empleado['EmpleadoId']
            periodo = datetime.now(utc_minus_3).strftime("%Y-%m")
            bonif = Decimal(str(empleado.get('EmpleadoBonificacionTipo', 1)))

            item = {
                'EntityId': f"EMP#{emp_id}",
                'PeriodId': f"SAL#{periodo}",
                'EmpleadoId': emp_id,
                'EmpleadoNombre': empleado['EmpleadoNombre'],
                'EmpleadoCuenta': empleado['EmpleadoCuenta'],
                'Periodo': periodo,
                'SalarioBruto': Decimal(str(empleado['SalarioBruto'])),
                'Bonificacion': bonif,
                'SalarioLiquido': Decimal(str(empleado['SalarioLiquido'])),
                'EstadoPago': 'ListoParaPagar',
                'FechaInsercion': empleado.get('FechaInsercion', ahora_uy),
                'UltimaActualizacion': ahora_uy
            }

            batch.put_item(Item=item)
            print(f"Insertado: {item['EntityId']} / {item['PeriodId']}")

    return {
        'statusCode': 200,
        'body': json.dumps(f"{len(event)} empleados insertados correctamente en DynamoDB", default=str)
    }
