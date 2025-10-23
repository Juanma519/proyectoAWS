@echo off
:: Nombre del bucket de destino
SET BUCKET=ejecucion-sueldos-balde-impuestos-bonificaciones

:: Carpeta local donde están los CSV
SET CARPETA_LOCAL=C:\Users\Marcos Montenegro\Documents\GitHub\proyectoAWS\Modulo2\csv

aws s3 cp "%CARPETA_LOCAL%\franjas_irpf.csv" "s3://%BUCKET%/franjas_irpf.csv"
aws s3 cp "%CARPETA_LOCAL%\bps_trabajador.csv" "s3://%BUCKET%/bps_trabajador.csv"
aws s3 cp "%CARPETA_LOCAL%\bonificaciones.csv" "s3://%BUCKET%/bonificaciones.csv"

echo Archivos subidos correctamente al bucket %BUCKET%
:: pause
