#!/bin/bash

# Script para probar el flujo de eventos
# Uso: ./test-flow.sh [dev|prod]

set -e

ENVIRONMENT=${1:-dev}
PROJECT_NAME="aws-architecture"

echo "================================================"
echo "  Testing Event Flow"
echo "================================================"
echo "Environment: $ENVIRONMENT"
echo "================================================"

# Verificar AWS CLI
if ! command -v aws &> /dev/null; then
    echo "❌ Error: AWS CLI is not installed"
    exit 1
fi

# Obtener información de los recursos
echo ""
echo "🔍 Getting resource information..."

LAMBDA_RDS=$(aws lambda list-functions --query "Functions[?FunctionName=='${PROJECT_NAME}-${ENVIRONMENT}-rds-processor'].FunctionName" --output text)
LAMBDA_EB=$(aws lambda list-functions --query "Functions[?FunctionName=='${PROJECT_NAME}-${ENVIRONMENT}-eventbridge-router'].FunctionName" --output text)
LAMBDA_SQS=$(aws lambda list-functions --query "Functions[?FunctionName=='${PROJECT_NAME}-${ENVIRONMENT}-sqs-processor'].FunctionName" --output text)

echo "  ✅ Lambda RDS Processor: $LAMBDA_RDS"
echo "  ✅ Lambda EB Router: $LAMBDA_EB"
echo "  ✅ Lambda SQS Processor: $LAMBDA_SQS"

# Test 1: Enviar evento a EventBridge
echo ""
echo "📤 Test 1: Sending custom event to EventBridge..."

aws events put-events \
    --entries '[{
        "Source": "custom.rds.processor",
        "DetailType": "RDS Event Processed",
        "Detail": "{\"test\": \"data\", \"timestamp\": \"'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'\", \"message\": \"Test event from script\"}"
    }]'

echo "  ✅ Event sent to EventBridge"

# Esperar procesamiento
echo ""
echo "⏳ Waiting 10 seconds for processing..."
sleep 10

# Verificar logs de Lambda
echo ""
echo "📝 Checking Lambda logs..."

echo ""
echo "--- Lambda RDS Processor Logs (last 5 minutes) ---"
aws logs tail /aws/lambda/$LAMBDA_RDS --since 5m --format short | tail -20

echo ""
echo "--- Lambda EventBridge Router Logs (last 5 minutes) ---"
aws logs tail /aws/lambda/$LAMBDA_EB --since 5m --format short | tail -20

echo ""
echo "--- Lambda SQS Processor Logs (last 5 minutes) ---"
aws logs tail /aws/lambda/$LAMBDA_SQS --since 5m --format short | tail -20

# Verificar SQS
echo ""
echo "📬 Checking SQS queue..."
QUEUE_URL=$(aws sqs list-queues --query "QueueUrls[?contains(@, '${PROJECT_NAME}-${ENVIRONMENT}-queue')]" --output text)

if [ -n "$QUEUE_URL" ]; then
    QUEUE_ATTRS=$(aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names All)
    MSG_COUNT=$(echo "$QUEUE_ATTRS" | jq -r '.Attributes.ApproximateNumberOfMessages // "0"')
    echo "  ✅ Queue URL: $QUEUE_URL"
    echo "  📊 Messages in queue: $MSG_COUNT"
else
    echo "  ⚠️  Queue not found"
fi

# Verificar DynamoDB
echo ""
echo "🗄️  Checking DynamoDB..."
TABLE_NAME="${PROJECT_NAME}-${ENVIRONMENT}-table"
ITEM_COUNT=$(aws dynamodb scan --table-name "$TABLE_NAME" --select COUNT --output json 2>/dev/null | jq -r '.Count // 0')

if [ $? -eq 0 ]; then
    echo "  ✅ Table: $TABLE_NAME"
    echo "  📊 Items in table: $ITEM_COUNT"
    
    if [ "$ITEM_COUNT" -gt 0 ]; then
        echo ""
        echo "  Last 3 items:"
        aws dynamodb scan --table-name "$TABLE_NAME" --limit 3 | jq -r '.Items[] | "    - ID: \(.id.S), Timestamp: \(.timestamp.S)"'
    fi
else
    echo "  ⚠️  Table not found or error accessing it"
fi

# Verificar S3
echo ""
echo "🪣 Checking S3..."
BUCKET_NAME="${PROJECT_NAME}-${ENVIRONMENT}-data-bucket"
FILE_COUNT=$(aws s3 ls "s3://${BUCKET_NAME}/processed/" --recursive 2>/dev/null | wc -l)

if [ $? -eq 0 ]; then
    echo "  ✅ Bucket: $BUCKET_NAME"
    echo "  📊 Files in bucket: $FILE_COUNT"
    
    if [ "$FILE_COUNT" -gt 0 ]; then
        echo ""
        echo "  Last 3 files:"
        aws s3 ls "s3://${BUCKET_NAME}/processed/" --recursive | tail -3
    fi
else
    echo "  ⚠️  Bucket not found or error accessing it"
fi

echo ""
echo "================================================"
echo "  ✅ Test completed!"
echo "================================================"
echo ""
echo "💡 Tips:"
echo "  - Monitor logs in real-time: aws logs tail /aws/lambda/$LAMBDA_SQS --follow"
echo "  - View CloudWatch dashboard: https://console.aws.amazon.com/cloudwatch/"
echo "  - Check EventBridge: https://console.aws.amazon.com/events/"
echo ""
