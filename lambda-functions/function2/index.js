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
            console.log('Processing employee:', employeeData.empleadoId);
            
            // Get tax rules from S3 (with caching)
            const taxRules = await getTaxRules();
            
            // Calculate net salary
            const calculation = calculateNetSalary(employeeData, taxRules);
            
            // Save to DynamoDB with status 'ListoParaPagar'
            await saveToDynamoDB(employeeData, calculation);
            
            results.push({
                empleadoId: employeeData.empleadoId,
                status: 'success',
                salarioNeto: calculation.salarioNeto
            });
            
            console.log(`Employee ${employeeData.empleadoId} processed successfully`);
            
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
    const { salarioBase, bonificacion } = employeeData;
    
    // Calculate gross salary (base + bonus)
    const salarioBruto = salarioBase + bonificacion;
    
    // Find applicable tax bracket
    const taxBracket = taxRules.taxBrackets.find(bracket => 
        salarioBruto >= bracket.minSalary && 
        salarioBruto <= bracket.maxSalary
    ) || taxRules.taxBrackets[taxRules.taxBrackets.length - 1];
    
    // Calculate taxes
    const impuestoRenta = salarioBruto * (taxBracket.taxRate / 100);
    const seguroSocial = salarioBruto * (taxRules.socialSecurityRate / 100);
    const totalImpuestos = impuestoRenta + seguroSocial;
    
    // Calculate net salary
    const salarioNeto = salarioBruto - totalImpuestos;
    
    const calculation = {
        salarioBase,
        bonificacion,
        salarioBruto,
        impuestoRenta: parseFloat(impuestoRenta.toFixed(2)),
        seguroSocial: parseFloat(seguroSocial.toFixed(2)),
        totalImpuestos: parseFloat(totalImpuestos.toFixed(2)),
        salarioNeto: parseFloat(salarioNeto.toFixed(2)),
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
    
    const item = {
        EntityId: String(employeeData.empleadoId), // PK
        PeriodId: `PAYROLL#${employeeData.processingMonth}`, // SK
        Nombre: employeeData.nombre,
        Apellido: employeeData.apellido,
        CuentaBancaria: employeeData.cuentaBancaria,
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
        MesProcesamiento: employeeData.processingMonth,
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

