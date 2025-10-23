@echo off
echo Enviando mensajes a la cola SQS...
:: Pon el URL de tu Queue
set QUEUE_URL=https://sqs.us-east-1.amazonaws.com/833956330970/proyectoAWS-EjecucionSalario

aws sqs send-message --queue-url %QUEUE_URL% --message-body "{\"EmpleadoId\": 1, \"EmpleadoNombre\": \"Ana Torres\", \"EmpleadoCuenta\": \"384920\", \"EmpleadoSalarioPesos\": 75000, \"EmpleadoBonificacionTipo\": 1}"
aws sqs send-message --queue-url %QUEUE_URL% --message-body "{\"EmpleadoId\": 2, \"EmpleadoNombre\": \"Carlos Ruiz\", \"EmpleadoCuenta\": \"105837\", \"EmpleadoSalarioPesos\": 82000, \"EmpleadoBonificacionTipo\": 0}"
aws sqs send-message --queue-url %QUEUE_URL% --message-body "{\"EmpleadoId\": 3, \"EmpleadoNombre\": \"Lucia Gomez\", \"EmpleadoCuenta\": \"927314\", \"EmpleadoSalarioPesos\": 95000, \"EmpleadoBonificacionTipo\": 2}"
aws sqs send-message --queue-url %QUEUE_URL% --message-body "{\"EmpleadoId\": 4, \"EmpleadoNombre\": \"Mariano Silva\", \"EmpleadoCuenta\": \"583021\", \"EmpleadoSalarioPesos\": 67000, \"EmpleadoBonificacionTipo\": -1}"
aws sqs send-message --queue-url %QUEUE_URL% --message-body "{\"EmpleadoId\": 5, \"EmpleadoNombre\": \"Valeria Costa\", \"EmpleadoCuenta\": \"712590\", \"EmpleadoSalarioPesos\": 88000, \"EmpleadoBonificacionTipo\": 1}"

echo Mensajes enviados correctamente.
:: pause
