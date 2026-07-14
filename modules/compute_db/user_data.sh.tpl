#!/bin/bash
sudo dnf update -y
sudo dnf install python3-pip git unzip -y
pip3 install flask pymysql

# Create app directory
mkdir -p /app
cd /app

# Download the python app from S3 bucket created by Terraform
aws s3 cp s3://${s3_bucket_name}/Python_App.zip .
unzip Python_App.zip
cd "Python App"

# Export the connection strings
export DB_HOST="${db_host}"
export DB_USER="${db_user}"
export DB_PASSWORD="${db_password}"
export DB_NAME="${db_name}"

# Run the application on standard HTTP port 80
sudo -E python3 app.py