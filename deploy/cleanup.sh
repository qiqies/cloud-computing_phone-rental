#!/usr/bin/env bash
# Hapus semua resource varian sandbox.
set -euo pipefail

REGION="us-east-1"
BUCKET="phone-rental-533730"
FUNCS="createRental getRental updateRental deleteRental"

for F in $FUNCS; do
  NAME="rental-$F"
  aws lambda delete-function-url-config --function-name "$NAME" --region "$REGION" || true
  aws lambda delete-function --function-name "$NAME" --region "$REGION" || true
done

aws s3 rm "s3://$BUCKET" --recursive || true
aws s3api delete-bucket --bucket "$BUCKET" --region "$REGION" || true
echo "Cleanup selesai."