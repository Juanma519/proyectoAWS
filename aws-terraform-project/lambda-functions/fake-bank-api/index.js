/**
 * Lambda Function: Fake Bank API
 * Returns 200 or 400 randomly based on randint 0..6 (<=5 => 200, 6 => 400)
 */

exports.handler = async (event) => {
    const body = typeof event === 'string' ? JSON.parse(event) : (event.body ? JSON.parse(event.body) : event);

    const accountNumber = body?.accountNumber;
    const amount = body?.amount;
    const employeeId = body?.employeeId;

    // 80% success rate
    const success = Math.random() > 0.2;
    const statusCode = success ? 200 : 400;

    const response = {
        success,
        statusCode,
        transactionId: `TXN-${Date.now()}-${Math.random().toString(36).substr(2, 9).toUpperCase()}`,
        timestamp: new Date().toISOString(),
        accountNumber,
        amount,
        employeeId,
        message: success ? 'Payment processed successfully' : 'Payment failed'
    };

    return {
        statusCode,
        body: JSON.stringify(response)
    };
};


