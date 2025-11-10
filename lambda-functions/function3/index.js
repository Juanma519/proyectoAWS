/**
 * Lambda Function 4: Bank Payment Processor (FakeAPI)
 * 
 * Triggered by: DynamoDB Streams (when EstadoPago = 'ListoParaPagar')
 * Purpose: Simulate payment to bank API and update payment status
 */

const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocument } = require('@aws-sdk/lib-dynamodb');
const { LambdaClient, InvokeCommand } = require('@aws-sdk/client-lambda');

const dynamoDbClient = new DynamoDBClient({});
const docClient = DynamoDBDocument.from(dynamoDbClient);
const lambdaClient = new LambdaClient({});

exports.handler = async (event) => {
    console.log('Bank payment process started:', JSON.stringify(event, null, 2));
    
    const results = [];
    
    // Process each DynamoDB Stream record
    for (const record of event.Records) {
        try {
            // Only process INSERT and MODIFY events where EstadoPago = 'ListoParaPagar'
            if (record.eventName === 'INSERT' || record.eventName === 'MODIFY') {
                const newImage = record.dynamodb.NewImage;
                
                // Check if this record is ready for payment
                if (newImage.EstadoPago && newImage.EstadoPago.S === 'ListoParaPagar') {
                    const entityId = newImage.EntityId.S;
                    const periodId = newImage.PeriodId.S;
                    const salarioNeto = parseFloat(newImage.SalarioNeto.N);
                    // Use Email as account identifier (or CuentaBancaria if available)
                    const accountIdentifier = newImage.Email?.S || newImage.CuentaBancaria?.S || `account-${entityId}`;
                    
                    console.log(`Processing payment for EntityId: ${entityId}, Amount: ${salarioNeto}`);
                    
                    // Invoke Fake Bank API Lambda
                    const functionName = process.env.FAKE_BANK_FUNCTION_NAME;
                    const invokeRes = await lambdaClient.send(new InvokeCommand({
                        FunctionName: functionName,
                        InvocationType: 'RequestResponse',
                        Payload: Buffer.from(JSON.stringify({
                            accountNumber: accountIdentifier,
                            amount: salarioNeto,
                            employeeId: entityId
                        }))
                    }));

                    const payloadString = Buffer.from(invokeRes.Payload || []).toString('utf-8');
                    const parsed = payloadString ? JSON.parse(payloadString) : {};
                    const body = typeof parsed.body === 'string' ? JSON.parse(parsed.body) : parsed.body || parsed;
                    const paymentResult = {
                        success: Boolean(body?.success),
                        statusCode: body?.statusCode || 500,
                        transactionId: body?.transactionId || `TXN-${Date.now()}`,
                        timestamp: body?.timestamp || new Date().toISOString(),
                        message: body?.message || 'Unknown'
                    };
                    
                    // Update DynamoDB with payment result
                    await updatePaymentStatus(entityId, periodId, paymentResult);
                    
                    results.push({
                        entityId,
                        status: paymentResult.success ? 'Pagado' : 'Fallido',
                        amount: salarioNeto
                    });
                    
                    console.log(`Payment ${paymentResult.success ? 'successful' : 'failed'} for entity ${entityId}`);
                }
            }
            
        } catch (error) {
            console.error('Error processing payment:', error);
            results.push({
                error: error.message
            });
            // Don't throw - we want to process other records
        }
    }
    
    return {
        statusCode: 200,
        body: JSON.stringify({
            message: 'Bank payment processing completed',
            results: results
        })
    };
};

// FakeAPI call moved to separate Lambda (invoked above)

/**
 * Update payment status in DynamoDB
 */
async function updatePaymentStatus(entityId, periodId, paymentResult) {
    const tableName = process.env.DYNAMODB_TABLE_NAME;
    
    const params = {
        TableName: tableName,
        Key: {
            EntityId: entityId,
            PeriodId: periodId
        },
        UpdateExpression: 'SET EstadoPago = :estado, FechaPago = :fecha, TransactionId = :txnId, PaymentMessage = :message',
        ExpressionAttributeValues: {
            ':estado': paymentResult.success ? 'Pagado' : 'Fallido',
            ':fecha': paymentResult.timestamp,
            ':txnId': paymentResult.transactionId,
            ':message': paymentResult.message
        },
        ReturnValues: 'ALL_NEW'
    };
    
    const result = await docClient.update(params);
    console.log(`Updated payment status for ${entityId}:`, result.Attributes);
    
    return result;
}

