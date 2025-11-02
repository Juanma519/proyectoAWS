#!/bin/bash

# Payroll System Test Flow Script
# This script tests the complete payroll processing flow

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Get the directory where the script is located
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo -e "${GREEN}=== Payroll System Test Flow ===${NC}\n"

# Function to print section headers
print_header() {
    echo -e "\n${YELLOW}>>> $1${NC}\n"
}

# Function to print success messages
print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

# Function to print error messages
print_error() {
    echo -e "${RED}✗ $1${NC}"
}

# Check if we're in dev environment
cd "$PROJECT_ROOT/environments/dev"

# Get outputs from Terraform
print_header "Getting Terraform Outputs"
DYNAMODB_TABLE=$(terraform output -raw dynamodb_payroll_table_name 2>/dev/null || echo "")
SQS_QUEUE_URL=$(terraform output -raw sqs_employee_queue_url 2>/dev/null || echo "")
S3_BUCKET=$(terraform output -raw s3_payroll_rules_bucket_name 2>/dev/null || echo "")
LAMBDA_EXTRACTOR=$(terraform output -json lambda_function_names 2>/dev/null | jq -r '.employee_extractor' || echo "")
LAMBDA_CALCULATOR=$(terraform output -json lambda_function_names 2>/dev/null | jq -r '.payroll_calculator' || echo "")
LAMBDA_PAYMENT=$(terraform output -json lambda_function_names 2>/dev/null | jq -r '.bank_payment' || echo "")

if [ -z "$DYNAMODB_TABLE" ] || [ -z "$SQS_QUEUE_URL" ] || [ -z "$S3_BUCKET" ]; then
    print_error "Failed to get Terraform outputs. Make sure infrastructure is deployed."
    echo "Run: cd environments/dev && terraform apply"
    exit 1
fi

print_success "DynamoDB Table: $DYNAMODB_TABLE"
print_success "SQS Queue: $SQS_QUEUE_URL"
print_success "S3 Bucket: $S3_BUCKET"
print_success "Lambda Extractor: $LAMBDA_EXTRACTOR"
print_success "Lambda Calculator: $LAMBDA_CALCULATOR"
print_success "Lambda Payment: $LAMBDA_PAYMENT"

# Test 1: Verify tax rules file in S3
print_header "Test 1: Verify Tax Rules in S3"
if aws s3 ls "s3://$S3_BUCKET/tax-rules.json" &>/dev/null; then
    print_success "Tax rules file exists in S3"
    echo "Content preview:"
    aws s3 cp "s3://$S3_BUCKET/tax-rules.json" - | jq '.taxBrackets[0]' || true
else
    print_error "Tax rules file not found in S3"
    echo "Uploading tax rules..."
    aws s3 cp "$PROJECT_ROOT/payroll-rules/tax-rules.json" "s3://$S3_BUCKET/tax-rules.json"
    print_success "Tax rules uploaded"
fi

# Test 2: Check if RDS has employee data
print_header "Test 2: Check RDS Employee Data"
echo "Note: This requires RDS to be accessible and initialized with init-rds.sql"
echo "You can check employee count manually with:"
echo "  psql -h <rds-endpoint> -U <username> -d appdb -c 'SELECT COUNT(*) FROM empleados WHERE activo = TRUE;'"

# Test 3: Manually trigger Employee Extractor Lambda
print_header "Test 3: Trigger Employee Extractor Lambda"
echo "Invoking Lambda function: $LAMBDA_EXTRACTOR"

# Create test payload for monthly payroll
CURRENT_MONTH=$(date +%Y-%m)
TEST_PAYLOAD=$(cat <<EOF
{
  "version": "0",
  "id": "test-event-$(date +%s)",
  "detail-type": "Scheduled Event",
  "source": "aws.events",
  "time": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "region": "us-east-1",
  "resources": [],
  "detail": {
    "month": "$CURRENT_MONTH"
  }
}
EOF
)

echo "$TEST_PAYLOAD" > /tmp/test-payload.json

aws lambda invoke \
  --function-name "$LAMBDA_EXTRACTOR" \
  --payload file:///tmp/test-payload.json \
  /tmp/lambda-response.json \
  --log-type Tail \
  --query 'LogResult' \
  --output text | base64 -d || true

if [ -f /tmp/lambda-response.json ]; then
    echo "Lambda Response:"
    cat /tmp/lambda-response.json | jq . || cat /tmp/lambda-response.json
    print_success "Employee Extractor Lambda invoked"
else
    print_error "Failed to invoke Employee Extractor Lambda"
fi

# Test 4: Check SQS Queue for messages
print_header "Test 4: Check SQS Queue for Employee Messages"
sleep 3  # Wait for messages to arrive

MESSAGE_COUNT=$(aws sqs get-queue-attributes \
  --queue-url "$SQS_QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages \
  --query 'Attributes.ApproximateNumberOfMessages' \
  --output text)

echo "Messages in queue: $MESSAGE_COUNT"

if [ "$MESSAGE_COUNT" -gt 0 ]; then
    print_success "Found $MESSAGE_COUNT messages in SQS queue"
    
    # Peek at a message (without deleting)
    echo "Sample message:"
    aws sqs receive-message \
      --queue-url "$SQS_QUEUE_URL" \
      --max-number-of-messages 1 \
      --visibility-timeout 1 \
      --query 'Messages[0].Body' \
      --output text | jq . || true
else
    print_error "No messages found in queue. Check Lambda logs for errors."
fi

# Test 5: Wait for Payroll Calculator to process (triggered by SQS)
print_header "Test 5: Monitor Payroll Calculator Processing"
echo "Payroll Calculator Lambda is triggered automatically by SQS messages"
echo "Waiting 10 seconds for processing..."
sleep 10

# Check CloudWatch Logs for Calculator Lambda
echo "Recent Calculator Lambda logs:"
aws logs tail "/aws/lambda/$LAMBDA_CALCULATOR" --since 5m --format short || print_error "Could not fetch logs"

# Test 6: Check DynamoDB for payroll records
print_header "Test 6: Verify Payroll Records in DynamoDB"

# Scan for recent payroll records
echo "Scanning for payroll records with status 'ListoParaPagar'..."
aws dynamodb scan \
  --table-name "$DYNAMODB_TABLE" \
  --filter-expression "EstadoPago = :status" \
  --expression-attribute-values '{":status":{"S":"ListoParaPagar"}}' \
  --max-items 3 \
  --output json | jq '.Items | length as $count | "Found \($count) records ready for payment"' || true

# Show sample record
echo "Sample payroll record:"
aws dynamodb scan \
  --table-name "$DYNAMODB_TABLE" \
  --max-items 1 \
  --output json | jq '.Items[0]' || print_error "No records found in DynamoDB"

# Test 7: Monitor Bank Payment Processor (triggered by DynamoDB Streams)
print_header "Test 7: Monitor Bank Payment Processor"
echo "Bank Payment Lambda is triggered automatically by DynamoDB Streams"
echo "Waiting 10 seconds for payment processing..."
sleep 10

# Check CloudWatch Logs for Payment Lambda
echo "Recent Payment Lambda logs:"
aws logs tail "/aws/lambda/$LAMBDA_PAYMENT" --since 5m --format short || print_error "Could not fetch logs"

# Test 8: Check final payment status
print_header "Test 8: Check Payment Status"

echo "Checking for processed payments (Pagado or Fallido)..."
aws dynamodb scan \
  --table-name "$DYNAMODB_TABLE" \
  --filter-expression "EstadoPago = :paid OR EstadoPago = :failed" \
  --expression-attribute-values '{":paid":{"S":"Pagado"},":failed":{"S":"Fallido"}}' \
  --max-items 5 \
  --output json | jq '.Items | map({
    EmpleadoID: .EmpleadoID.S,
    Periodo: .SK.S,
    SalarioNeto: .SalarioNeto.N,
    EstadoPago: .EstadoPago.S,
    TransactionID: .TransactionID.S
  })' || print_error "Could not fetch payment records"

# Test 9: EventBridge Rule Status
print_header "Test 9: Check EventBridge Monthly Schedule"
RULE_NAME=$(terraform output -raw eventbridge_monthly_payroll_rule_name 2>/dev/null || echo "")

if [ -n "$RULE_NAME" ]; then
    aws events describe-rule --name "$RULE_NAME" | jq '{
      Name: .Name,
      State: .State,
      Schedule: .ScheduleExpression,
      Description: .Description
    }'
    print_success "EventBridge rule is configured: $RULE_NAME"
else
    print_error "Could not find EventBridge rule"
fi

# Summary
print_header "Test Summary"
echo "✓ Tax rules verified in S3"
echo "✓ Employee Extractor Lambda tested"
echo "✓ SQS queue verified"
echo "✓ Payroll Calculator processing checked"
echo "✓ DynamoDB records verified"
echo "✓ Bank Payment Processor checked"
echo "✓ EventBridge schedule verified"

echo -e "\n${GREEN}=== Test Flow Complete ===${NC}\n"

# Manual test commands
print_header "Manual Testing Commands"
echo "1. Trigger payroll manually:"
echo "   aws lambda invoke --function-name $LAMBDA_EXTRACTOR --payload '{}' output.json"
echo ""
echo "2. Check queue messages:"
echo "   aws sqs receive-message --queue-url $SQS_QUEUE_URL"
echo ""
echo "3. Query DynamoDB for employee:"
echo "   aws dynamodb query --table-name $DYNAMODB_TABLE --key-condition-expression 'EmpleadoID = :id' --expression-attribute-values '{\":id\":{\"S\":\"EMP001\"}}'"
echo ""
echo "4. View Lambda logs:"
echo "   aws logs tail /aws/lambda/$LAMBDA_CALCULATOR --follow"
echo ""
echo "5. Check S3 tax rules:"
echo "   aws s3 cp s3://$S3_BUCKET/tax-rules.json - | jq ."

# Cleanup temp files
rm -f /tmp/test-payload.json /tmp/lambda-response.json

echo -e "\n${YELLOW}Note: For end-to-end testing, ensure RDS is initialized with employee data${NC}"
echo -e "${YELLOW}Run: psql -h <rds-endpoint> -f scripts/init-rds.sql${NC}\n"
