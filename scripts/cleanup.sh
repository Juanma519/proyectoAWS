#!/bin/bash

# Cleanup script to remove leftover AWS resources that can block a fresh Terraform deploy
# Usage:
#   ./cleanup.sh [dev|prod] [-y]
#
# - Environment defaults to 'dev'
# - Pass -y to skip the interactive confirmation
#
# This script is idempotent: missing resources are ignored.

set -euo pipefail

ENVIRONMENT="${1:-dev}"
AUTO_APPROVE="${2:-}"

# Resolve repo root relative to this script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$SCRIPT_DIR/.."

# Detect AWS region (fallback to us-east-1)
REGION="$(aws configure get region 2>/dev/null || true)"
if [[ -z "$REGION" || "$REGION" == "None" ]]; then
  REGION="us-east-1"
fi

# Allow overriding project name via env var; default matches variables.tf
PROJECT_NAME="${PROJECT_NAME:-aws-architecture}"

# Derived names (match Terraform locals/variables)
BUCKET_NAME="${PROJECT_NAME}-${ENVIRONMENT}-payroll-rules"
SQS_QUEUE_NAME="${PROJECT_NAME}-${ENVIRONMENT}-employee-queue"
RDS_IDENTIFIER="${PROJECT_NAME}-${ENVIRONMENT}-employees"
DB_SUBNET_GROUP_NAME="${RDS_IDENTIFIER}-subnet-group"
SECRET_NAME="/${ENVIRONMENT}/${RDS_IDENTIFIER}/aurora-credentials"
EVENTBRIDGE_RULE_NAME="${PROJECT_NAME}-${ENVIRONMENT}-monthly-payroll"

# Lambda log groups
LOG_GROUPS=(
  "/aws/lambda/${PROJECT_NAME}-${ENVIRONMENT}-employee-extractor"
  "/aws/lambda/${PROJECT_NAME}-${ENVIRONMENT}-payroll-calculator"
  "/aws/lambda/${PROJECT_NAME}-${ENVIRONMENT}-bank-payment"
)

confirm() {
  if [[ "$AUTO_APPROVE" == "-y" ]]; then
    return 0
  fi
  echo "================================================"
  echo "AWS Cleanup"
  echo "Environment : $ENVIRONMENT"
  echo "Region      : $REGION"
  echo "Project     : $PROJECT_NAME"
  echo "Will attempt to delete residual resources:"
  echo "  - S3 bucket: $BUCKET_NAME (and all objects)"
  echo "  - Log groups: ${LOG_GROUPS[*]}"
  echo "  - Secrets Manager secret: $SECRET_NAME"
  echo "  - DB subnet group: $DB_SUBNET_GROUP_NAME"
  echo "  - SQS queue: $SQS_QUEUE_NAME"
  echo "  - EventBridge rule: $EVENTBRIDGE_RULE_NAME"
  echo "================================================"
  read -r -p "Type 'yes' to proceed: " ans
  [[ "$ans" == "yes" ]]
}

info()  { echo -e "[INFO]  $*"; }
warn()  { echo -e "[WARN]  $*"; }
error() { echo -e "[ERROR] $*"; }

# Helpers are best-effort and ignore not-found errors
delete_log_group() {
  local name="$1"
  aws logs delete-log-group --log-group-name "$name" --region "$REGION" 2>/dev/null || true
}

empty_and_delete_bucket() {
  local name="$1"
  # Empty (ignore errors if bucket not found)
  aws s3 rm "s3://$name" --recursive --region "$REGION" 2>/dev/null || true
  # Remove bucket
  aws s3 rb "s3://$name" --force --region "$REGION" 2>/dev/null || true
}

delete_secret() {
  local name="$1"
  # If secret exists and is scheduled for deletion, restore then force delete to free the name immediately
  if aws secretsmanager describe-secret --secret-id "$name" --region "$REGION" >/dev/null 2>&1; then
    local deleted
    deleted=$(aws secretsmanager describe-secret --secret-id "$name" --region "$REGION" --query 'DeletedDate' --output text 2>/dev/null || true)
    if [[ -n "$deleted" && "$deleted" != "None" ]]; then
      aws secretsmanager restore-secret --secret-id "$name" --region "$REGION" 2>/dev/null || true
    fi
    aws secretsmanager delete-secret \
      --secret-id "$name" \
      --force-delete-without-recovery \
      --region "$REGION" 2>/dev/null || true
  fi
}

delete_db_subnet_group() {
  local name="$1"
  aws rds delete-db-subnet-group \
    --db-subnet-group-name "$name" \
    --region "$REGION" 2>/dev/null || true
}

delete_queue_by_name() {
  local qname="$1"
  local url
  url=$(aws sqs get-queue-url --queue-name "$qname" --region "$REGION" --query 'QueueUrl' --output text 2>/dev/null || true)
  if [[ -n "$url" && "$url" != "None" ]]; then
    aws sqs purge-queue --queue-url "$url" --region "$REGION" 2>/dev/null || true
    aws sqs delete-queue --queue-url "$url" --region "$REGION" 2>/dev/null || true
  fi
}

delete_eventbridge_rule() {
  local rule="$1"
  # Remove targets first
  local target_ids
  target_ids=$(aws events list-targets-by-rule --rule "$rule" --region "$REGION" --query 'Targets[].Id' --output text 2>/dev/null || true)
  if [[ -n "$target_ids" && "$target_ids" != "None" ]]; then
    aws events remove-targets --rule "$rule" --ids $target_ids --region "$REGION" 2>/dev/null || true
  fi
  aws events delete-rule --name "$rule" --region "$REGION" 2>/dev/null || true
}

# Try to use Terraform outputs as a more reliable source if available
hydrate_from_tf_outputs() {
  local env_dir="$PROJECT_ROOT/environments/$ENVIRONMENT"
  if [[ -d "$env_dir/.terraform" ]]; then
    pushd "$env_dir" >/dev/null || return 0
    local out
    out=$(terraform output -raw s3_payroll_rules_bucket_name 2>/dev/null || true)
    if [[ -n "$out" ]]; then BUCKET_NAME="$out"; fi
    popd >/dev/null || true
  fi
}

main() {
  if ! command -v aws >/dev/null 2>&1; then
    error "AWS CLI is required. Install: https://aws.amazon.com/cli/"
    exit 1
  fi

  confirm || { warn "Cancelled"; exit 1; }

  hydrate_from_tf_outputs || true

  info "Deleting CloudWatch log groups..."
  for lg in "${LOG_GROUPS[@]}"; do delete_log_group "$lg"; done

  info "Deleting Secrets Manager secret..."
  delete_secret "$SECRET_NAME"

  info "Deleting RDS DB subnet group..."
  delete_db_subnet_group "$DB_SUBNET_GROUP_NAME"

  info "Deleting SQS queue..."
  delete_queue_by_name "$SQS_QUEUE_NAME"

  info "Deleting EventBridge rule..."
  delete_eventbridge_rule "$EVENTBRIDGE_RULE_NAME"

  info "Emptying and deleting S3 bucket..."
  empty_and_delete_bucket "$BUCKET_NAME"

  echo "================================================"
  echo "✅ Cleanup finished."
  echo "Environment: $ENVIRONMENT | Region: $REGION"
  echo "If Terraform state exists, now run: terraform destroy or fresh deploy."
  echo "================================================"
}

main "$@"
