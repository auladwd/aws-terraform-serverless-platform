"""Serverless status & ping API backed by Amazon DynamoDB (AWS Free Tier)."""

from __future__ import annotations

import json
import os
import uuid
from datetime import datetime, timezone
from decimal import Decimal
from typing import Any

import boto3
from botocore.exceptions import ClientError

_dynamodb_resource = None


def get_table():
    """Return a cached DynamoDB Table resource for the configured table name."""
    global _dynamodb_resource
    table_name = os.environ.get("DYNAMODB_TABLE", "")
    if not table_name:
        raise ValueError("DYNAMODB_TABLE environment variable is not set")
    if _dynamodb_resource is None:
        _dynamodb_resource = boto3.resource("dynamodb")
    return _dynamodb_resource.Table(table_name)


class DecimalEncoder(json.JSONEncoder):
    """JSON encoder that converts DynamoDB Decimal values into int or float."""

    def default(self, obj: Any) -> Any:
        if isinstance(obj, Decimal):
            return int(obj) if obj % 1 == 0 else float(obj)
        return super().default(obj)


def _response(status_code: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type",
        },
        "body": json.dumps(body, cls=DecimalEncoder),
    }


def _extract_route(event: dict[str, Any]) -> tuple[str, str]:
    """Extract (HTTP method, path) from API Gateway HTTP API v2 or v1 events."""
    request_ctx = event.get("requestContext") or {}
    http_info = request_ctx.get("http") or {}
    method = (
        http_info.get("method")
        or event.get("httpMethod")
        or "GET"
    ).upper()
    path = (
        event.get("rawPath")
        or http_info.get("path")
        or event.get("path")
        or "/"
    )
    return method, path


def _parse_json_body(event: dict[str, Any]) -> dict[str, Any]:
    raw_body = event.get("body")
    if not raw_body:
        return {}
    if isinstance(raw_body, dict):
        return raw_body
    try:
        parsed = json.loads(raw_body)
        return parsed if isinstance(parsed, dict) else {"value": parsed}
    except json.JSONDecodeError:
        return {}


def lambda_handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    """Handle /health, /status, and /ping requests."""
    method, path = _extract_route(event)
    environment = os.environ.get("ENVIRONMENT", "dev")
    project = os.environ.get("PROJECT_NAME", "aws-free-tier-platform")

    if method == "OPTIONS":
        return _response(200, {"ok": True})

    if method == "GET" and path.endswith("/health"):
        return _response(
            200,
            {
                "status": "healthy",
                "service": project,
                "environment": environment,
                "timestamp": datetime.now(timezone.utc).isoformat(),
            },
        )

    try:
        table = get_table()
    except ValueError as exc:
        return _response(500, {"error": str(exc)})

    if method == "POST" and path.endswith("/ping"):
        payload = _parse_json_body(event)
        event_id = str(uuid.uuid4())
        timestamp = datetime.now(timezone.utc).isoformat()
        source = str(payload.get("source", "api"))[:64]
        message = str(payload.get("message", "ping"))[:256]

        item = {
            "event_id": event_id,
            "timestamp": timestamp,
            "environment": environment,
            "source": source,
            "message": message,
        }
        try:
            table.put_item(Item=item)
        except ClientError as exc:
            return _response(502, {"error": "Failed to write to DynamoDB", "detail": str(exc)})

        return _response(201, {"recorded": True, "item": item})

    if method == "GET" and path.endswith("/status"):
        try:
            result = table.scan(Limit=10)
        except ClientError as exc:
            return _response(502, {"error": "Failed to read from DynamoDB", "detail": str(exc)})

        items = sorted(
            result.get("Items", []),
            key=lambda x: x.get("timestamp", ""),
            reverse=True,
        )
        return _response(
            200,
            {
                "service": project,
                "environment": environment,
                "recent_events_count": len(items),
                "recent_events": items[:5],
            },
        )

    return _response(
        404,
        {
            "error": "Route not found",
            "method": method,
            "path": path,
            "available_routes": ["GET /health", "GET /status", "POST /ping"],
        },
    )
