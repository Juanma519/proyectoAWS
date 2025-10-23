# Modulo 2: SQS + Lambda + S3 + DynamoDB + VPC Endpoints

Esta parte es donde se calculan los impuestos y bonificaciones, en S3 deben estar la información sobre los impuestos para calcularlos, idem con bonificaciones. Siendo así:
Bonificación puede tener varios valores (-1,0,1,2), donde entendemos que:
-1: El empleado no tiene un puesto donde se apliquen bonificaciones.
0: El empleado no ha cumplido con las expectativas del mes.
1: El empleado ha cumplido con las expectativas del mes(115%).
2: El Empleado ha superado ampliamente las expectativas del mes(130%)
Para cada caso pueden elegir qué bonificación puede tener cada uno, pero en -1 y 0 el salario debe ser el 100%, luego para Bonificación=1 o Bonificacion=2 pueden poner que sea 115% y 130% respectivamente .

## Necesitan

1- Levantar la Arquitectura no creada, Esta puede ser las lambdas, el S3 y dynamoDB a parte de la VPC donde se aplican las lambdas con los respectivos VPC Endpoints.
2- Hacer Ingesta de datos en S3 para ver los impuestos, no tienen porque ser todo, pero algunos como el IRPF, Fonasa entre ellos es importante, ahi es donde tendremos la info sobre los valores de cada Bonificación.
3- Crear la tabla de DynamoDB con su Access Pattern(Planteó usar PK= EMP#<EmpleadoId> y como SK= SAL#<YYYY-MM>)

Nota\*) el SK de SALario debe seguir el formato YYYY-MM, entonces el salario de marzo 2026 sera SAL#2026-03, no vayan a colocar SAL#2026-3.
Deben habilitar DynamoDB Streams para que se manejen los LOGS y se puedan disparar lambdas.

## Flujo de Cobro Impuestos:

- Salario Nominal (Bruto)

  │

  ▼

- Bonificaciones y extras

  │

  ▼

- Aportes BPS (15% aprox.)

  │

  ▼

- IRPF (según escala)

  │

  ▼

- Otros descuentos (seguro, sindicato, préstamos)

  │

  ▼

  Salario Líquido (depositado al trabajador)
