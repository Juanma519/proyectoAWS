import json
import boto3
import pandas as pd
from io import StringIO
import os
from datetime import datetime, timezone, timedelta

#env
bucket_name = os.environ.get('BUCKET_NAME')
key_bonificacion = os.environ.get('BONIFICACIONES')
key_bps = os.environ.get('BPS')
key_irpf = os.environ.get('IRPF')
data_layer_function = os.environ.get('DATA_LAYER_FUNCTION')

s3_client = boto3.client('s3')
lambda_client = boto3.client('lambda')

def read_csv_from_s3( bucket, key):
    print(f"DEBUG: bucket={bucket}, key={key}")
    obj = s3_client.get_object(Bucket=bucket, Key=key)
    data = obj['Body'].read().decode('utf-8')
    df = pd.read_csv(StringIO(data))
    return df

def lambda_handler(event, context):

    if not all([bucket_name, key_bonificacion, key_bps, key_irpf]):
        return {
            'statusCode': 400,
            'body': 'Faltan variables de entorno: BUCKET_NAME, BONIFICACIONES, BPS o IRPF'
        }

    # Leer CSVs desde S3
    df_bonif = read_csv_from_s3(bucket_name, key_bonificacion)
    df_bps = read_csv_from_s3(bucket_name, key_bps)
    df_irpf = read_csv_from_s3(bucket_name, key_irpf)


    print(f'Recibidos {len(event['Records'])} mensajes')


    empleados_final = []
    utc_minus_3 = timezone(timedelta(hours=-3))

    for registro in event['Records']:
        body = registro['body']
        registro_id = registro['messageId']

        print(f'Procesando mensaje: {registro_id}')

        try:
            empleado = json.loads(body)
            print(f'Datos:{empleado}')

            salario_bruto = empleado['EmpleadoSalarioPesos']

            bonif_row = df_bonif.loc[df_bonif['bonificacion'] == empleado['EmpleadoBonificacionTipo'], 'porcentaje']
            bonif_pct = bonif_row.values[0] if len(bonif_row) > 0 else 1.0

            bps_rate = df_bps['Tasa (%)'].iloc[0] / 100
            descuento_bps = salario_bruto * bps_rate

            irpf_monto = 0
            for _, row in df_irpf.iterrows():
                if salario_bruto >= row['Desde (UYU)']:
                    limite_superior = row['Hasta (UYU)'] if pd.notna(row['Hasta (UYU)']) else salario_bruto
                    tramo = min(salario_bruto, limite_superior) - row['Desde (UYU)']
                    if tramo > 0:
                        irpf_monto += tramo * (row['Tasa (%)'] / 100)

            salario_con_bonf = salario_bruto * bonif_pct

            salario_liquido = salario_con_bonf - descuento_bps - irpf_monto

            empleados_final.append({
                'EmpleadoId': empleado['EmpleadoId'],
                'EmpleadoNombre': empleado['EmpleadoNombre'],
                'EmpleadoCuenta': empleado['EmpleadoCuenta'],
                'SalarioBruto': salario_bruto,
                'EmpleadoBonificacionTipo': empleado['EmpleadoBonificacionTipo'],
                'SalarioLiquido': float(salario_liquido),
                'FechaInsercion': datetime.now(utc_minus_3).isoformat()
            })

        except Exception as e:
            print(f"Error procesando mensaje {registro_id}: {e}")
            return {
                'statusCode': 400,
                'body': json.dumps(f'Error mensaje{registro_id}: {e}')
            }
            
    lambda_client.invoke(
            FunctionName=data_layer_function,
            InvocationType='Event',  # asíncrono
            Payload=json.dumps(empleados_final).encode('utf-8')
        )

    for emp in empleados_final:
        print(emp)
    
    return {
        'statusCode': 200,
        'body': json.dumps('Completados todos los mensajes')
    }
