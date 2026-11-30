import unittest

from app.main import app


class RoutesTest(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_index_returns_hello_world_page(self):
        response = self.client.get("/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.mimetype, "text/html")
        self.assertIn("<h1>Hello world</h1>", response.get_data(as_text=True))

    def test_healthz_returns_ok(self):
        response = self.client.get("/healthz")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_json(), {"status": "ok"})


if __name__ == "__main__":
    unittest.main()
