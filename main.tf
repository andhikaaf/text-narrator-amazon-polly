terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-northeast-1" 
}

# ---------------------------------------------------------
# 1. S3 BUCKET FOR AUDIO STORAGE
# ---------------------------------------------------------
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "audio_storage" {
  bucket        = "polly-audio-storage-${random_id.bucket_suffix.hex}"
  force_destroy = true 
}

# ---------------------------------------------------------
# 2. IAM ROLE & POLICIES FOR LAMBDA
# ---------------------------------------------------------
resource "aws_iam_role" "lambda_exec_role" {
  name = "polly_narrator_lambda_execution_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "polly_access" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonPollyFullAccess"
}

resource "aws_iam_role_policy_attachment" "s3_access" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

# ---------------------------------------------------------
# 3. LAMBDA FUNCTION AUTOMATION
# ---------------------------------------------------------
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "index.mjs" 
  output_path = "${path.module}/lambda_function.zip"
}

resource "aws_lambda_function" "text_narrator" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "text-to-speech-narrator"
  role             = aws_iam_role.lambda_exec_role.arn
  handler          = "index.handler"
  runtime          = "nodejs22.x"
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  timeout          = 10 

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.audio_storage.id
    }
  }
}

# ---------------------------------------------------------
# 4. OUTPUTS
# ---------------------------------------------------------
output "s3_bucket_name" {
  description = "The dynamically created S3 bucket where your narration files live."
  value       = aws_s3_bucket.audio_storage.id
}

output "lambda_function_name" {
  description = "The name of your deployed Lambda function."
  value       = aws_lambda_function.text_narrator.function_name
}