import json

def lambda_handler(event, context):


    print(f'Recibidos {len(event['Records'])} mensajes')

    for registro in event['Records']:
        body = registro['body']
        registro_id = registro['messageId']

        print(f'Procesando mensaje: {registro_id}')

        try:
            data = json.loads(body)
            print(f'Datos:{data}')

            pass

        except:
        
            pass
        
        pass

    
    return {
        'statusCode': 200,
        'body': json.dumps('Hello from Lambda!')
    }
