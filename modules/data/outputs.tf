output "database_endpoint" { value = aws_db_instance.postgres.address }
output "bucket_name" { value = aws_s3_bucket.artifacts.bucket }
output "bucket_arn" { value = aws_s3_bucket.artifacts.arn }
output "encryption_key_arn" { value = aws_kms_key.data.arn }

output "contract" {
  value = {
    public_database   = aws_db_instance.postgres.publicly_accessible
    storage_encrypted = aws_db_instance.postgres.storage_encrypted
    managed_password  = aws_db_instance.postgres.manage_master_user_password
    backup_days       = aws_db_instance.postgres.backup_retention_period
    multi_az          = aws_db_instance.postgres.multi_az
    protect_delete    = aws_db_instance.postgres.deletion_protection
    bucket_encryption = one(one(aws_s3_bucket_server_side_encryption_configuration.artifacts.rule).apply_server_side_encryption_by_default).sse_algorithm
    bucket_block = alltrue([
      aws_s3_bucket_public_access_block.artifacts.block_public_acls,
      aws_s3_bucket_public_access_block.artifacts.block_public_policy,
      aws_s3_bucket_public_access_block.artifacts.ignore_public_acls,
      aws_s3_bucket_public_access_block.artifacts.restrict_public_buckets,
    ])
  }
}
