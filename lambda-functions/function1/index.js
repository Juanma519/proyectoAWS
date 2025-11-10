/**
 * Lambda Function 1: Employee Data Extractor
 *
 * Triggered by: EventBridge (monthly schedule)
 * Purpose: Extract employee data from RDS and publish to SQS for payroll processing
 */

const { Client } = require('pg');
const { SQSClient, SendMessageCommand } = require("@aws-sdk/client-sqs");
const { SecretsManagerClient, GetSecretValueCommand } = require("@aws-sdk/client-secrets-manager");

const sqs = new SQSClient({});
const secretsManager = new SecretsManagerClient({});

exports.handler = async (event) => {
  console.log("Payroll process initiated:", JSON.stringify(event, null, 2));
  
  let client;

  try {
    const dbHost = process.env.DB_HOST;
    const dbSecretArn = process.env.DB_SECRET_ARN;
    const database = process.env.DATABASE_NAME || "appdb";
    const queueUrl = process.env.SQS_QUEUE_URL;

    if (!dbHost || !dbSecretArn || !queueUrl) {
      throw new Error("Missing required environment variables");
    }

    // Get database credentials from Secrets Manager
    console.log("Fetching database credentials...");
    const secretResponse = await secretsManager.send(
      new GetSecretValueCommand({ SecretId: dbSecretArn })
    );
    const secret = JSON.parse(secretResponse.SecretString);

    // Connect to PostgreSQL
    client = new Client({
      host: dbHost,
      port: 5432,
      database: database,
      user: secret.username,
      password: secret.password,
      ssl: { rejectUnauthorized: false }
    });

    await client.connect();
    console.log("Connected to PostgreSQL");

    // Create employees table if it doesn't exist
    await client.query(`
      CREATE TABLE IF NOT EXISTS employees (
        employee_id SERIAL PRIMARY KEY,
        first_name VARCHAR(100) NOT NULL,
        last_name VARCHAR(100) NOT NULL,
        email VARCHAR(255) UNIQUE NOT NULL,
        department VARCHAR(100),
        position VARCHAR(100),
        salary DECIMAL(10, 2) NOT NULL,
        hire_date DATE NOT NULL,
        active BOOLEAN DEFAULT true,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Insert sample data if table is empty
    const countResult = await client.query('SELECT COUNT(*) FROM employees');
    if (parseInt(countResult.rows[0].count) === 0) {
      console.log("Inserting sample employee data...");
      await client.query(`
        INSERT INTO employees (first_name, last_name, email, department, position, salary, hire_date) VALUES
        ('Juan', 'Pérez', 'juan.perez@empresa.com', 'IT', 'Developer', 75000.00, '2023-01-15'),
        ('María', 'González', 'maria.gonzalez@empresa.com', 'HR', 'Manager', 85000.00, '2022-06-01'),
        ('Carlos', 'Rodríguez', 'carlos.rodriguez@empresa.com', 'IT', 'Senior Developer', 95000.00, '2021-03-10'),
        ('Ana', 'Martínez', 'ana.martinez@empresa.com', 'Finance', 'Accountant', 65000.00, '2023-08-20'),
        ('Luis', 'López', 'luis.lopez@empresa.com', 'Sales', 'Sales Representative', 55000.00, '2024-01-05')
      `);
    }

    // Query employees
    const sqlStatement = `
      SELECT 
        employee_id,
        first_name,
        last_name,
        email,
        department,
        position,
        salary,
        hire_date
      FROM employees
      WHERE active = true
      ORDER BY employee_id
    `;

    console.log("Executing SQL query to fetch employees...");
    const result = await client.query(sqlStatement);
    const employees = result.rows;
    console.log(`Found ${employees.length} employees to process`);

    console.log(`Found ${employees.length} active employees`);

    // Process each employee and send to SQS
    let successCount = 0;
    for (const employee of employees) {
      const message = {
        employee_id: employee.employee_id,
        first_name: employee.first_name,
        last_name: employee.last_name,
        email: employee.email,
        department: employee.department,
        position: employee.position,
        salary: parseFloat(employee.salary),
        hire_date: employee.hire_date,
        processing_month: new Date().toISOString().slice(0, 7), // YYYY-MM
        timestamp: new Date().toISOString(),
      };

      console.log(`Sending employee ${employee.employee_id} to SQS:`, message);

      await sqs.send(
        new SendMessageCommand({
          QueueUrl: queueUrl,
          MessageBody: JSON.stringify(message),
          MessageAttributes: {
            employee_id: {
              DataType: "Number",
              StringValue: employee.employee_id.toString(),
            },
            processing_month: {
              DataType: "String",
              StringValue: message.processing_month,
            },
          },
        })
      );

      successCount++;
    }

    await client.end();
    console.log(`Successfully processed ${successCount} employees`);

    return {
      statusCode: 200,
      body: JSON.stringify({
        message: "Payroll process initiated successfully",
        employeesProcessed: successCount,
        processingMonth: new Date().toISOString().slice(0, 7),
      }),
    };
  } catch (error) {
    console.error("Error processing payroll:", error);
    if (client) {
      try {
        await client.end();
      } catch (closeError) {
        console.error("Error closing connection:", closeError);
      }
    }
    throw error;
  }
};
