data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-202*-x86_64"]
  }
}

resource "aws_db_subnet_group" "rds" {
  name       = "rds-private-subnet-group"
  subnet_ids = var.private_subnet_ids
  tags       = { Name = "RDS Private Subnet Group" }
}

resource "aws_db_instance" "mysql" {
  identifier             = "demo-mysql-instance"
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t4g.micro"
  allocated_storage      = 20
  db_name                = "demo_db"
  username               = var.db_username
  password               = var.db_password
  db_subnet_group_name   = aws_db_subnet_group.rds.name
  vpc_security_group_ids = [var.rds_sg_id]
  skip_final_snapshot    = true
}

resource "aws_lb" "external" {
  name               = "app-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.alb_sg_id]
  subnets            = var.public_subnet_ids
}

resource "aws_lb_target_group" "app" {
  name     = "app-target-group"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    path                = "/"
    port                = "80"
    healthy_threshold   = 3
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.external.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

resource "aws_launch_template" "app" {
  name_prefix   = "app-launch-template-"
  image_id      = data.aws_ami.al2023.id
  instance_type = var.instance_type

  # Add this block inside your launch template:
  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2_profile.arn
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [var.ec2_sg_id]
  }

  # Update this block to include the bucket name:
  user_data = base64encode(templatefile("${path.module}/user_data.sh.tpl", {
    db_host        = aws_db_instance.mysql.address
    db_user        = var.db_username
    db_password    = var.db_password
    db_name        = "demo_db"
    s3_bucket_name = aws_s3_bucket.app_bucket.id # Adds the dynamic bucket string
  }))

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "app" {
  name                = "app-asg"
  vpc_zone_identifier = var.private_subnet_ids
  target_group_arns   = [aws_lb_target_group.app.arn]
  min_size            = 1
  max_size            = 3
  desired_capacity    = 2

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "app-asg-worker"
    propagate_at_launch = true
  }
}
# Create a unique S3 bucket name
resource "aws_s3_bucket" "app_bucket" {
  bucket_prefix = "my-python-app-bucket-"
  force_destroy = true
}

# Automatically upload your local Python zip file to the S3 bucket
resource "aws_s3_object" "app_code" {
  bucket = aws_s3_bucket.app_bucket.id
  key    = "Python_App.zip"
  source = "${path.root}/Python App.zip" # Looks for the zip in your root folder
  etag   = filemd5("${path.root}/Python App.zip")
}

# IAM Role allowing EC2 to read from S3
resource "aws_iam_role" "ec2_s3_role" {
  name = "ec2-s3-readonly-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = { Service = "ec2.amazonaws.com" }
      }
    ]
  })
}

# Attach AmazonS3ReadOnlyAccess policy to the role
resource "aws_iam_role_policy_attachment" "s3_read" {
  role       = aws_iam_role.ec2_s3_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

# Create the instance profile container for the EC2 launch template
resource "aws_iam_instance_profile" "ec2_profile" {
  name = "ec2-s3-instance-profile"
  role = aws_iam_role.ec2_s3_role.name
}
