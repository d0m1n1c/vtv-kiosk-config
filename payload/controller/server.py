from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from urllib.parse import urlparse
from pathlib import Path
import subprocess
import urllib.request
import json
import os


BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"
CONFIG_PATH = Path("/var/lib/vtv-kiosk/config.json")

DEFAULT_CONFIG = {
    "targetUrl": "https://checkout.example.invalid/kiosk",
    "recentTargets": []
}


def load_config():
    if not CONFIG_PATH.exists():
        save_config(DEFAULT_CONFIG)
        return DEFAULT_CONFIG.copy()

    try:
        with open(CONFIG_PATH, "r") as f:
            data = json.load(f)

        config = {
            **DEFAULT_CONFIG,
            **data
        }

        if not isinstance(config.get("recentTargets"), list):
            config["recentTargets"] = []

        config["recentTargets"] = [
            str(url)
            for url in config["recentTargets"]
            if url
        ][:3]

        return config

    except Exception:
        return DEFAULT_CONFIG.copy()


def save_config(config):
    temp_path = CONFIG_PATH.with_suffix(".tmp")

    with open(temp_path, "w") as f:
        json.dump(config, f, indent=2)

    temp_path.replace(CONFIG_PATH)


def run_nmcli(args, timeout=30):
    try:
        return subprocess.run(
            ["nmcli", *args],
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout
        )

    except subprocess.TimeoutExpired:
        class TimeoutResult:
            returncode = 124
            stdout = ""
            stderr = "NetworkManager operation timed out."

        return TimeoutResult()


def interface_info(interface):
    state_result = run_nmcli([
        "-t",
        "-f",
        "GENERAL.STATE",
        "device",
        "show",
        interface
    ])

    connected = False

    for line in state_result.stdout.splitlines():
        if line.startswith("GENERAL.STATE:"):
            value = line.split(":", 1)[1].strip()
            connected = value.startswith("100")
            break

    ip_result = run_nmcli([
        "-t",
        "-f",
        "IP4.ADDRESS",
        "device",
        "show",
        interface
    ])

    ip_address = None

    for line in ip_result.stdout.splitlines():
        if line.startswith("IP4.ADDRESS"):
            value = line.split(":", 1)[1].strip()

            if value:
                ip_address = value.split("/", 1)[0]
                break

    return {
        "connected": connected,
        "ipAddress": ip_address
    }


def wifi_status():
    result = run_nmcli([
        "-t",
        "-f",
        "DEVICE,TYPE,STATE,CONNECTION",
        "device",
        "status"
    ])

    for line in result.stdout.splitlines():
        parts = line.split(":", 3)

        if (
            len(parts) == 4
            and parts[0] == "wlan0"
            and parts[1] == "wifi"
        ):
            state = parts[2]
            ssid = parts[3]

            info = interface_info("wlan0")

            return {
                "connected": state == "connected",
                "ssid": ssid if state == "connected" else None,
                "ipAddress": info["ipAddress"]
            }

    return {
        "connected": False,
        "ssid": None,
        "ipAddress": None
    }


def ethernet_status():
    return interface_info("eth0")


def wifi_networks():
    run_nmcli([
        "radio",
        "wifi",
        "on"
    ])

    run_nmcli([
        "device",
        "wifi",
        "rescan"
    ])

    result = run_nmcli([
        "-t",
        "--escape",
        "no",
        "-f",
        "SSID,SIGNAL,SECURITY",
        "device",
        "wifi",
        "list"
    ])

    networks = {}

    for line in result.stdout.splitlines():
        if not line.strip():
            continue

        parts = line.split(":")

        if len(parts) < 3:
            continue

        ssid = parts[0].strip()
        signal_text = parts[1].strip()
        security = ":".join(parts[2:]).strip()

        if not ssid:
            continue

        try:
            signal = int(signal_text)
        except ValueError:
            signal = 0

        secure = bool(
            security
            and security != "--"
        )

        network = {
            "ssid": ssid,
            "signal": signal,
            "security": security,
            "secure": secure
        }

        existing = networks.get(ssid)

        if (
            existing is None
            or signal > existing["signal"]
        ):
            networks[ssid] = network

    return sorted(
        networks.values(),
        key=lambda item: item["signal"],
        reverse=True
    )


def connect_wifi(ssid, password):
    if not ssid:
        return {
            "ok": False,
            "message": "SSID is required."
        }

    run_nmcli([
        "connection",
        "delete",
        ssid
    ])

    result = run_nmcli([
        "connection",
        "add",
        "type",
        "wifi",
        "ifname",
        "wlan0",
        "con-name",
        ssid,
        "ssid",
        ssid
    ])

    if result.returncode != 0:
        return {
            "ok": False,
            "message":
                result.stderr.strip()
                or result.stdout.strip()
                or "Unable to create Wi-Fi connection."
        }

    if password:
        result = run_nmcli([
            "connection",
            "modify",
            ssid,
            "802-11-wireless-security.key-mgmt",
            "wpa-psk",
            "802-11-wireless-security.psk",
            password
        ])

        if result.returncode != 0:
            return {
                "ok": False,
                "message":
                    result.stderr.strip()
                    or result.stdout.strip()
                    or "Unable to configure Wi-Fi security."
            }

    result = run_nmcli([
        "--wait",
        "20",
        "connection",
        "up",
        ssid
    ])

    if result.returncode == 0:
        return {
            "ok": True,
            "message": f"Connected to {ssid}."
        }

    return {
        "ok": False,
        "message":
            result.stderr.strip()
            or result.stdout.strip()
            or f"Unable to connect to {ssid}."
    }


def target_ready(url):
    try:
        request = urllib.request.Request(
            url,
            headers={
                "User-Agent": "VTV-Kiosk-Controller"
            }
        )

        with urllib.request.urlopen(
            request,
            timeout=2
        ) as response:

            return (
                200
                <= response.status
                < 500
            )

    except Exception:
        return False


class Handler(SimpleHTTPRequestHandler):

    def translate_path(self, path):
        path = urlparse(path).path

        if path in ("/", "/stay"):
            path = "/index.html"

        return str(
            STATIC_DIR
            / path.lstrip("/")
        )


    def log_message(self, format, *args):
        pass


    def send_json(self, data, status=200):
        body = json.dumps(
            data
        ).encode("utf-8")

        self.send_response(status)

        self.send_header(
            "Content-Type",
            "application/json"
        )

        self.send_header(
            "Content-Length",
            str(len(body))
        )

        self.send_header(
            "Cache-Control",
            "no-store"
        )

        self.end_headers()

        self.wfile.write(body)


    def read_json(self):
        length = int(
            self.headers.get(
                "Content-Length",
                "0"
            )
        )

        body = self.rfile.read(length)

        if not body:
            return {}

        return json.loads(
            body.decode("utf-8")
        )


    def do_GET(self):
        parsed = urlparse(self.path)

        if parsed.path == "/api/status":

            config = load_config()
            target_url = config["targetUrl"]

            self.send_json({
                "wifi": wifi_status(),
                "ethernet": ethernet_status(),
                "targetReady": target_ready(target_url),
                "targetUrl": target_url
            })

            return


        if parsed.path == "/api/config":

            self.send_json(
                load_config()
            )

            return


        if parsed.path == "/api/wifi/networks":

            self.send_json({
                "networks": wifi_networks()
            })

            return


        if parsed.path == "/api/health":

            self.send_json({
                "ok": True
            })

            return


        return super().do_GET()


    def do_POST(self):
        parsed = urlparse(self.path)


        if parsed.path == "/api/wifi/connect":

            try:
                data = self.read_json()

                ssid = str(
                    data.get(
                        "ssid",
                        ""
                    )
                ).strip()

                password = str(
                    data.get(
                        "password",
                        ""
                    )
                )

                result = connect_wifi(
                    ssid,
                    password
                )

                self.send_json(
                    result,
                    200 if result["ok"] else 400
                )

            except Exception as error:

                self.send_json({
                    "ok": False,
                    "message": str(error)
                }, 500)

            return


        if parsed.path == "/api/config":

            try:
                data = self.read_json()

                target_url = str(
                    data.get(
                        "targetUrl",
                        ""
                    )
                ).strip()

                parsed_url = urlparse(
                    target_url
                )

                if (
                    parsed_url.scheme not in (
                        "http",
                        "https"
                    )
                    or not parsed_url.netloc
                ):

                    self.send_json({
                        "ok": False,
                        "message":
                            "Target must be a valid http:// or https:// URL."
                    }, 400)

                    return


                config = load_config()

                old_target = str(
                    config.get(
                        "targetUrl",
                        ""
                    )
                ).strip()

                history = config.get(
                    "recentTargets",
                    []
                )

                # The target we're leaving becomes the
                # most recent preset.
                if (
                    old_target
                    and old_target != target_url
                ):
                    history = [
                        old_target,
                        *history
                    ]

                # Remove duplicates, remove the newly
                # selected target, and preserve order.
                clean_history = []

                for url in history:
                    url = str(url).strip()

                    if (
                        not url
                        or url == target_url
                        or url in clean_history
                    ):
                        continue

                    clean_history.append(url)

                    if len(clean_history) == 3:
                        break


                config["targetUrl"] = target_url
                config["recentTargets"] = clean_history

                save_config(
                    config
                )


                self.send_json({
                    "ok": True,
                    "targetUrl": target_url,
                    "recentTargets": clean_history
                })


            except Exception as error:

                self.send_json({
                    "ok": False,
                    "message": str(error)
                }, 500)

            return


        self.send_json({
            "ok": False,
            "message": "Not found"
        }, 404)


if __name__ == "__main__":

    os.chdir(
        STATIC_DIR
    )

    server = ThreadingHTTPServer(
        (
            "127.0.0.1",
            8765
        ),
        Handler
    )

    print(
        "VTV kiosk controller running at "
        "http://127.0.0.1:8765"
    )

    server.serve_forever()
