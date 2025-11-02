#!/bin/bash

# Script para destruir la infraestructura en AWS
# Uso: ./destroy.sh [dev|prod]

set -e

ENVIRONMENT=${1:-dev}
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$SCRIPT_DIR/.."
ENV_DIR="$PROJECT_ROOT/environments/$ENVIRONMENT"

echo "================================================"
echo "  AWS Architecture Destroy Script"
echo "================================================"
echo "Environment: $ENVIRONMENT"
echo "Project Root: $PROJECT_ROOT"
echo "================================================"

# Verificar que el ambiente existe
if [ ! -d "$ENV_DIR" ]; then
    echo "❌ Error: Environment directory not found: $ENV_DIR"
    exit 1
fi

# Ir al directorio del ambiente
cd "$ENV_DIR"

# Verificar que Terraform está inicializado
if [ ! -d ".terraform" ]; then
    echo "❌ Error: Terraform not initialized"
    echo "Run './deploy.sh $ENVIRONMENT' first"
    exit 1
fi

# Mostrar recursos que serán destruidos
echo ""
echo "📋 Resources to be destroyed:"
terraform state list

echo ""
echo "⚠️  WARNING ⚠️"
echo "This will DESTROY all resources in the $ENVIRONMENT environment!"
echo "This includes:"
echo "  - All Lambda functions"
echo "  - DynamoDB table with all data"
echo "  - S3 bucket with all files"
echo "  - RDS database with all data"
echo "  - SQS queue with all messages"
echo "  - VPC and all networking resources"
echo ""
echo "This action CANNOT be undone!"
echo ""

read -p "Type 'yes' to confirm destruction: " -r
echo

if [[ $REPLY == "yes" ]]; then
    echo ""
    echo "🗑️  Destroying infrastructure..."
    terraform destroy -auto-approve
    
    echo ""
    echo "================================================"
    echo "  ✅ Infrastructure destroyed successfully!"
    echo "================================================"
else
    echo ""
    echo "❌ Destruction cancelled"
    exit 1
fi

echo "✨ Done!"
