/**
 * Lambda Function 1: Employee Data Extractor
 * 
 * Triggered by: EventBridge (monthly schedule)
 * Purpose: Extract employee data from RDS and publish to SQS for payroll processing
 */

const { RDSDataService } = require('@aws-sdk/client-rds-data');
const { SQS } = require('@aws-sdk/client-sqs');

const rdsData = new RDSDataService({});
const sqs = new SQS({});

exports.handler = async (event) => {
    console.log('Payroll process initiated:', JSON.stringify(event, null, 2));
    
    try {
        const dbClusterArn = process.env.DB_CLUSTER_ARN;
        const dbSecretArn = process.env.DB_SECRET_ARN;
        const database = process.env.DATABASE_NAME || 'appdb';
        const queueUrl = process.env.SQS_QUEUE_URL;
        
        if (!dbClusterArn || !dbSecretArn || !queueUrl) {
            throw new Error('Missing required environment variables');
        }
        
        // Query RDS to get all active employees
        const sqlStatement = `
            SELECT 
                empleado_id,
                nombre,
                apellido,
                cuenta_bancaria,
                salario_base,
                bonificacion
            FROM empleados
            WHERE activo = true
            ORDER BY empleado_id
        `;
        
        console.log('Executing SQL query to fetch employees...');
        
        const result = await rdsData.executeStatement({
            resourceArn: dbClusterArn,
            secretArn: dbSecretArn,
            database: database,
            sql: sqlStatement
        });
        
        const employees = result.records || [];
        console.log(`Found ${employees.length} employees to process`);
        
        // Publish each employee to SQS
        const publishPromises = employees.map(async (record, index) => {
            const employeeData = {
                empleadoId: record[0].longValue || record[0].stringValue,
                nombre: record[1].stringValue,
                apellido: record[2].stringValue,
                cuentaBancaria: record[3].stringValue,
                salarioBase: parseFloat(record[4].stringValue || record[4].doubleValue),
                bonificacion: parseFloat(record[5].stringValue || record[5].doubleValue || 0),
                processingMonth: new Date().toISOString().substring(0, 7), // YYYY-MM
                timestamp: new Date().toISOString()
            };
            
            const params = {
                QueueUrl: queueUrl,
                MessageBody: JSON.stringify(employeeData),
                MessageAttributes: {
                    'EmpleadoId': {
                        DataType: 'String',
                        StringValue: String(employeeData.empleadoId)
                    },
                    'ProcessingMonth': {
                        DataType: 'String',
                        StringValue: employeeData.processingMonth
                    }
                }
            };
            
            const sqsResult = await sqs.sendMessage(params);
            console.log(`Published employee ${employeeData.empleadoId} to SQS - MessageId: ${sqsResult.MessageId}`);
            
            return {
                empleadoId: employeeData.empleadoId,
                messageId: sqsResult.MessageId
            };
        });
        
        const publishedMessages = await Promise.all(publishPromises);
        
        console.log(`Successfully published ${publishedMessages.length} employees to SQS`);
        
        return {
            statusCode: 200,
            body: JSON.stringify({
                message: 'Payroll process initiated successfully',
                employeesProcessed: employees.length,
                publishedMessages: publishedMessages,
                processingMonth: new Date().toISOString().substring(0, 7)
            })
        };
        
    } catch (error) {
        console.error('Error processing payroll:', error);
        throw error;
    }
};

