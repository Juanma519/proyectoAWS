/**
 * Lambda Function 2: Payroll Calculator
 * 
 * Triggered by: SQS Queue (employee messages)
 * Purpose: Calculate net salary by applying taxes and bonuses from S3 rules,
 *          then save to DynamoDB with status 'ListoParaPagar'
 */

const { S3 } = require('@aws-sdk/client-s3');
const { DynamoDB } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocument } = require('@aws-sdk/lib-dynamodb');

const s3Client = new S3({});
const dynamoDbClient = new DynamoDB({});
const docClient = DynamoDBDocument.from(dynamoDbClient);

// Cache for tax rules to avoid multiple S3 calls
let taxRulesCache = null;
let cacheTimestamp = null;
const CACHE_TTL = 300000; // 5 minutes

exports.handler = async (event) => {
    console.log('Payroll calculation started:', JSON.stringify(event, null, 2));
    
    const results = [];
    
    // Process each SQS message (employee)
    for (const record of event.Records) {
        try {
            const employeeData = JSON.parse(record.body);
            console.log('Processing employee:', employeeData.employee_id || employeeData.empleadoId);
            
            // Get tax rules from S3 (with caching)
            const taxRules = await getTaxRules();
            
            // Calculate net salary
            const calculation = calculateNetSalary(employeeData, taxRules);
            
            // Save to DynamoDB with status 'ListoParaPagar'
            await saveToDynamoDB(employeeData, calculation);
            
            const employeeId = employeeData.employee_id || employeeData.empleadoId;
            results.push({
                empleadoId: employeeId,
                status: 'success',
                salarioNeto: calculation.salarioNeto
            });
            
            console.log(`Employee ${employeeId} processed successfully`);
            
        } catch (error) {
            console.error('Error processing employee:', error);
            results.push({
                empleadoId: record.messageId,
                status: 'error',
                error: error.message
            });
            throw error; // Re-throw to move message to DLQ
        }
    }
    
    return {
        statusCode: 200,
        body: JSON.stringify({
            message: 'Payroll calculations completed',
            results: results
        })
    };
};

/**
 * Get tax rules from S3 with caching
 */
async function getTaxRules() {
    const now = Date.now();
    
    // Return cached rules if still valid
    if (taxRulesCache && cacheTimestamp && (now - cacheTimestamp < CACHE_TTL)) {
        console.log('Using cached tax rules');
        return taxRulesCache;
    }
    
    const bucketName = process.env.S3_BUCKET_NAME;
    const rulesKey = process.env.TAX_RULES_KEY || 'payroll-rules/tax-rules.json';
    
    console.log(`Fetching tax rules from S3: s3://${bucketName}/${rulesKey}`);
    
    const params = {
        Bucket: bucketName,
        Key: rulesKey
    };
    
    const response = await s3Client.getObject(params);
    const rulesContent = await streamToString(response.Body);
    const rules = JSON.parse(rulesContent);
    
    // Update cache
    taxRulesCache = rules;
    cacheTimestamp = now;
    
    console.log('Tax rules loaded successfully');
    return rules;
}

/**
 * Calculate net salary applying taxes and bonuses
 */
function calculateNetSalary(employeeData, taxRules) {
    // Support both old format (salarioBase, bonificacion) and new format (salary)
    const salary = employeeData.salary || employeeData.salarioBase || 0;
    const bonus = employeeData.bonus || employeeData.bonificacion || 0;
    
    // Calculate gross salary (base + bonus)
    const grossSalary = salary + bonus;
    
    // Find applicable tax bracket
    const taxBracket = taxRules.taxBrackets.find(bracket => 
        grossSalary >= bracket.minSalary && 
        grossSalary <= bracket.maxSalary
    ) || taxRules.taxBrackets[taxRules.taxBrackets.length - 1];
    
    // Calculate taxes
    const incomeTax = grossSalary * (taxBracket.taxRate / 100);
    const socialSecurity = grossSalary * (taxRules.socialSecurityRate / 100);
    const totalTaxes = incomeTax + socialSecurity;
    
    // Calculate net salary
    const netSalary = grossSalary - totalTaxes;
    
    const calculation = {
        salarioBase: salary,
        bonificacion: bonus,
        salarioBruto: grossSalary,
        impuestoRenta: parseFloat(incomeTax.toFixed(2)),
        seguroSocial: parseFloat(socialSecurity.toFixed(2)),
        totalImpuestos: parseFloat(totalTaxes.toFixed(2)),
        salarioNeto: parseFloat(netSalary.toFixed(2)),
        tasaImpositiva: taxBracket.taxRate,
        calculationDate: new Date().toISOString()
    };
    
    console.log('Calculation completed:', calculation);
    return calculation;
}

/**
 * Save payroll data to DynamoDB with status 'ListoParaPagar'
 */
async function saveToDynamoDB(employeeData, calculation) {
    const tableName = process.env.DYNAMODB_TABLE_NAME;
    
    // Support both old and new data formats
    const employeeId = employeeData.employee_id || employeeData.empleadoId;
    const firstName = employeeData.first_name || employeeData.nombre;
    const lastName = employeeData.last_name || employeeData.apellido;
    const email = employeeData.email || employeeData.cuentaBancaria; // Using email as identifier
    const processingMonth = employeeData.processing_month || employeeData.processingMonth;
    
    const item = {
        EntityId: String(employeeId), // PK
        PeriodId: `PAYROLL#${processingMonth}`, // SK
        Nombre: firstName,
        Apellido: lastName,
        Email: email,
        Department: employeeData.department,
        Position: employeeData.position,
        SalarioBase: calculation.salarioBase,
        Bonificacion: calculation.bonificacion,
        SalarioBruto: calculation.salarioBruto,
        ImpuestoRenta: calculation.impuestoRenta,
        SeguroSocial: calculation.seguroSocial,
        TotalImpuestos: calculation.totalImpuestos,
        SalarioNeto: calculation.salarioNeto,
        TasaImpositiva: calculation.tasaImpositiva,
        EstadoPago: 'ListoParaPagar', // Trigger for next Lambda
        FechaCalculo: calculation.calculationDate,
        MesProcesamiento: processingMonth,
        TTL: Math.floor(Date.now() / 1000) + (365 * 24 * 60 * 60) // 1 year
    };
    
    const params = {
        TableName: tableName,
        Item: item
    };
    
    await docClient.put(params);
    console.log(`Saved to DynamoDB: EntityId=${item.EntityId}, PeriodId=${item.PeriodId}`);
}

/**
 * Convert stream to string
 */
async function streamToString(stream) {
    return new Promise((resolve, reject) => {
        const chunks = [];
        stream.on('data', (chunk) => chunks.push(chunk));
        stream.on('error', reject);
        stream.on('end', () => resolve(Buffer.concat(chunks).toString('utf-8')));
    });
}

