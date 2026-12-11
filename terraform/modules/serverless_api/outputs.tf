output "api_endpoint" {
  value = aws_apigatewayv2_api.http.api_endpoint
}

output "dynamodb_table_name" {
  value = aws_dynamodb_table.events.name
}

output "lambda_function_name" {
  value = aws_lambda_function.api.function_name
}
