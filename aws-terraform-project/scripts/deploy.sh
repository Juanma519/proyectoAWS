#!/bin/bash

# Script para desplegar la infraestructura en AWS
# Uso: ./deploy.sh [dev|prod]

set -e

ENVIRONMENT=${1:-dev}
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$SCRIPT_DIR/.."
ENV_DIR="$PROJECT_ROOT/environments/$ENVIRONMENT"

echo "================================================"
echo "  AWS Architecture Deployment Script"
echo "================================================"
echo "Environment: $ENVIRONMENT"
echo "Project Root: $PROJECT_ROOT"
echo "================================================"

# Verificar que el ambiente existe
if [ ! -d "$ENV_DIR" ]; then
    echo "❌ Error: Environment directory not found: $ENV_DIR"
    exit 1
fi

# Verificar que Terraform está instalado
if ! command -v terraform &> /dev/null; then
    echo "❌ Error: Terraform is not installed"
    echo "Please install Terraform: https://www.terraform.io/downloads.html"
    exit 1
fi

# Verificar que AWS CLI está instalado
if ! command -v aws &> /dev/null; then
    echo "❌ Error: AWS CLI is not installed"
    echo "Please install AWS CLI: https://aws.amazon.com/cli/"
    exit 1
fi

# Verificar credenciales de AWS
echo ""
echo "🔍 Checking AWS credentials..."
if ! aws sts get-caller-identity &> /dev/null; then
    echo "❌ Error: AWS credentials not configured"
    echo "Please configure AWS CLI: aws configure"
    exit 1
fi

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=$(aws configure get region)
echo "✅ AWS Account: $AWS_ACCOUNT_ID"
echo "✅ AWS Region: $AWS_REGION"

# Verificar que la contraseña de RDS está configurada
if [ -z "$TF_VAR_rds_master_password" ]; then
    echo ""
    echo "⚠️  Warning: RDS master password not set"
    echo "Please set the environment variable:"
    echo "  export TF_VAR_rds_master_password=\"YourSecurePassword123!\""
    read -p "Continue anyway? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Instalar dependencias de Lambda
echo ""
echo "📦 Installing Lambda dependencies..."

for func in function1 function2 function3; do
    FUNC_DIR="$PROJECT_ROOT/lambda-functions/$func"
    if [ -f "$FUNC_DIR/package.json" ]; then
        echo "  → Installing dependencies for $func..."
        cd "$FUNC_DIR"
        npm install --production --silent
        cd "$PROJECT_ROOT"
        echo "    ✅ $func dependencies installed"
    fi
done

# Ir al directorio del ambiente
cd "$ENV_DIR"

# Inicializar Terraform
echo ""
echo "🔧 Initializing Terraform..."
terraform init -upgrade

# Formatear archivos Terraform
echo ""
echo "🎨 Formatting Terraform files..."
terraform fmt -recursive

# Validar configuración
echo ""
echo "✅ Validating Terraform configuration..."
terraform validate

# Generar plan
echo ""
echo "📋 Generating Terraform plan..."
terraform plan -out=tfplan

# Confirmar despliegue
echo ""
echo "================================================"
read -p "Do you want to apply this plan? (yes/no): " -r
echo "================================================"

if [[ $REPLY == "yes" ]]; then
    echo ""
    echo "🚀 Deploying infrastructure..."
    terraform apply tfplan
    
    echo ""
    echo "================================================"
    echo "  ✅ Deployment completed successfully!"
    echo "================================================"
    echo ""
    echo "📊 Outputs:"
    terraform output
    
    echo ""
    echo "📝 Next steps:"
    echo "  1. Check CloudWatch logs: aws logs tail /aws/lambda/aws-architecture-$ENVIRONMENT-rds-processor --follow"
    echo "  2. Test the architecture: Send a test event to EventBridge"
    echo "  3. Monitor resources: Check AWS Console"
    echo ""
else
    echo ""
    echo "❌ Deployment cancelled"
    rm -f tfplan
    exit 1
fi

# Limpiar plan
rm -f tfplan

echo "✨ Done!"
