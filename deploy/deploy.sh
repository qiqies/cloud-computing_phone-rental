#!/usr/bin/env bash
# Deploy varian sandbox: S3 + 4 Lambda + Function URL (auth NONE, hanya untuk pengujian).
# Prasyarat: AWS CLI terkonfigurasi dengan kredensial Learner Lab (jangan disimpan di repo).
set -euo pipefail

REGION="us-east-1"
BUCKET="phone-rental-533730"
RUNTIME="${RUNTIME:-python3.12}"   # samakan dengan runtime di Console
FUNCS="createRental getRental updateRental deleteRental"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"

# 1. Bucket S3 privat
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# 2. Empat fungsi Lambda
for F in $FUNCS; do
  NAME="rental-$F"
  (cd "src/$F" && zip -q -r "/tmp/$NAME.zip" lambda_function.py)
  aws lambda create-function --function-name "$NAME" --region "$REGION" \
    --runtime "$RUNTIME" --handler lambda_function.lambda_handler \
    --role "$ROLE_ARN" --zip-file "fileb:///tmp/$NAME.zip" \
    --environment "Variables={BUCKET_NAME=$BUCKET}"
  aws lambda wait function-active-v2 --function-name "$NAME" --region "$REGION"
done

# 3. Function URL per fungsi (hanya untuk pengujian, dihapus oleh cleanup.sh)
for F in $FUNCS; do
  NAME="rental-$F"
  aws lambda create-function-url-config --function-name "$NAME" --region "$REGION" \
    --auth-type NONE
  aws lambda add-permission --function-name "$NAME" --region "$REGION" \
    --statement-id FunctionURLAllowPublicAccess \
    --action lambda:InvokeFunctionUrl --principal "*" \
    --function-url-auth-type NONE
  aws lambda get-function-url-config --function-name "$NAME" --region "$REGION" \
    --query FunctionUrl --output text
done
echo "Selesai. Jangan commit URL di atas ke repo."