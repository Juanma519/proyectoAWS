import os
import json
import boto3
from datetime import datetime, timezone, timedelta

dynamo_table_name = os.environ.get('SalaryTable') 

dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(dynamo_table_name)

utc_minus_3 = timezone(timedelta(hours=-3))

def lambda_handler(event, context):
    """
    Recibe un batch de empleados y los inserta en DynamoDB
    """
    print(f"Recibidos {len(event)} empleados")
    
    ahora_uy = datetime.now(utc_minus_3).isoformat()
    
    with table.batch_writer() as batch:
        for empleado in event:
            emp_id = empleado['EmpleadoId']
            periodo = datetime.now(utc_minus_3).strftime("%Y-%m")
            bonif = empleado.get('EmpleadoBonificacionTipo', 1)
            
            item = {
                'PK': f"EMP#{emp_id}",
                'SK': f"SAL#{periodo}",
                'EmpleadoId': emp_id,
                'EmpleadoNombre': empleado['EmpleadoNombre'],
                'EmpleadoCuenta': empleado['EmpleadoCuenta'],
                'Periodo': periodo,
                'SalarioBruto': float(empleado['SalarioBruto']),
                'Bonificacion': bonif,
                'SalarioLiquido': float(empleado['SalarioLiquido']),
                'EstadoPago': 'ListoParaPagar',
                'FechaInsercion': empleado.get('FechaInsercion', ahora_uy),
                'UltimaActualizacion': ahora_uy
            }
            
            batch.put_item(Item=item)
            print(f"Insertado: {item['PK']} / {item['SK']}")
    
    return {
        'statusCode': 200,
        'body': json.dumps(f"{len(event)} empleados insertados correctamente en DynamoDB")
    }
