/**
 * Lambda Function 4: Bank Payment Processor (FakeAPI)
 * 
 * Triggered by: DynamoDB Streams (when EstadoPago = 'ListoParaPagar')
 * Purpose: Simulate payment to bank API and update payment status
 */

const { DynamoDB } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocument } = require('@aws-sdk/lib-dynamodb');

const dynamoDbClient = new DynamoDB({});
const docClient = DynamoDBDocument.from(dynamoDbClient);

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
                    const empleadoId = newImage.EmpleadoID.S;
                    const sk = newImage.SK.S;
                    const salarioNeto = parseFloat(newImage.SalarioNeto.N);
                    const cuentaBancaria = newImage.CuentaBancaria.S;
                    
                    console.log(`Processing payment for Employee ID: ${empleadoId}, Amount: ${salarioNeto}`);
                    
                    // Simulate bank API call
                    const paymentResult = await callBankAPI({
                        accountNumber: cuentaBancaria,
                        amount: salarioNeto,
                        employeeId: empleadoId
                    });
                    
                    // Update DynamoDB with payment result
                    await updatePaymentStatus(empleadoId, sk, paymentResult);
                    
                    results.push({
                        empleadoId,
                        status: paymentResult.success ? 'Pagado' : 'Fallido',
                        amount: salarioNeto
                    });
                    
                    console.log(`Payment ${paymentResult.success ? 'successful' : 'failed'} for employee ${empleadoId}`);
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

/**
 * Simulate Bank API call
 * Returns 200 (success) or 400 (failure) pseudo-randomly
 */
async function callBankAPI(paymentData) {
    console.log('Calling FakeAPI Bank:', paymentData);
    
    // Simulate API delay
    await new Promise(resolve => setTimeout(resolve, 100 + Math.random() * 400));
    
    // Pseudo-random success/failure (80% success rate)
    const success = Math.random() > 0.2;
    const statusCode = success ? 200 : 400;
    
    const result = {
        success,
        statusCode,
        transactionId: `TXN-${Date.now()}-${Math.random().toString(36).substr(2, 9).toUpperCase()}`,
        timestamp: new Date().toISOString(),
        accountNumber: paymentData.accountNumber,
        amount: paymentData.amount,
        message: success ? 'Payment processed successfully' : 'Payment failed - insufficient funds or account blocked'
    };
    
    console.log('Bank API response:', result);
    return result;
}

/**
 * Update payment status in DynamoDB
 */
async function updatePaymentStatus(empleadoId, sk, paymentResult) {
    const tableName = process.env.DYNAMODB_TABLE_NAME;
    
    const params = {
        TableName: tableName,
        Key: {
            EmpleadoID: empleadoId,
            SK: sk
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
    console.log(`Updated payment status for ${empleadoId}:`, result.Attributes);
    
    return result;
}

