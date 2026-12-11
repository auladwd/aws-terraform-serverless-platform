"""Unit tests for the AWS Lambda API handler."""

import json
import os
import unittest
from decimal import Decimal
from unittest.mock import MagicMock, patch

import handler


class LambdaHandlerTest(unittest.TestCase):
    def setUp(self):
        os.environ["DYNAMODB_TABLE"] = "test-events-table"
        os.environ["ENVIRONMENT"] = "test"
        os.environ["PROJECT_NAME"] = "aws-free-tier-platform"

    def tearDown(self):
        handler._dynamodb_resource = None

    def test_health_endpoint(self):
        event = {
            "rawPath": "/health",
            "requestContext": {"http": {"method": "GET", "path": "/health"}},
        }
        resp = handler.lambda_handler(event, None)
        self.assertEqual(resp["statusCode"], 200)
        body = json.loads(resp["body"])
        self.assertEqual(body["status"], "healthy")
        self.assertEqual(body["environment"], "test")

    def test_options_cors_preflight(self):
        event = {
            "rawPath": "/ping",
            "requestContext": {"http": {"method": "OPTIONS", "path": "/ping"}},
        }
        resp = handler.lambda_handler(event, None)
        self.assertEqual(resp["statusCode"], 200)
        self.assertEqual(resp["headers"]["Access-Control-Allow-Origin"], "*")

    @patch.object(handler, "get_table")
    def test_post_ping_writes_to_dynamodb(self, mock_get_table):
        mock_table = MagicMock()
        mock_get_table.return_value = mock_table

        event = {
            "rawPath": "/ping",
            "requestContext": {"http": {"method": "POST", "path": "/ping"}},
            "body": json.dumps({"source": "ci-smoke-test", "message": "hello aws"}),
        }
        resp = handler.lambda_handler(event, None)
        self.assertEqual(resp["statusCode"], 201)
        body = json.loads(resp["body"])
        self.assertTrue(body["recorded"])
        self.assertEqual(body["item"]["source"], "ci-smoke-test")
        self.assertEqual(body["item"]["message"], "hello aws")
        mock_table.put_item.assert_called_once()

    @patch.object(handler, "get_table")
    def test_get_status_returns_sorted_events(self, mock_get_table):
        mock_table = MagicMock()
        mock_table.scan.return_value = {
            "Items": [
                {"event_id": "1", "timestamp": "2026-01-01T00:00:00+00:00", "count": Decimal("2")},
                {"event_id": "2", "timestamp": "2026-01-02T00:00:00+00:00", "count": Decimal("5")},
            ]
        }
        mock_get_table.return_value = mock_table

        event = {
            "rawPath": "/status",
            "requestContext": {"http": {"method": "GET", "path": "/status"}},
        }
        resp = handler.lambda_handler(event, None)
        self.assertEqual(resp["statusCode"], 200)
        body = json.loads(resp["body"])
        self.assertEqual(body["recent_events_count"], 2)
        self.assertEqual(body["recent_events"][0]["event_id"], "2")
        self.assertEqual(body["recent_events"][0]["count"], 5)

    @patch.object(handler, "get_table")
    def test_unknown_route_returns_404(self, mock_get_table):
        mock_get_table.return_value = MagicMock()
        event = {
            "rawPath": "/unknown",
            "requestContext": {"http": {"method": "GET", "path": "/unknown"}},
        }
        resp = handler.lambda_handler(event, None)
        self.assertEqual(resp["statusCode"], 404)


if __name__ == "__main__":
    unittest.main()
