#!/usr/bin/env python3
"""Create the Ed25519 key pair that signs manifest.json.

Run once, on a trusted machine. Store the private key only as the
APDIO_SIGNING_KEY secret of the publishing environment; the public key is
compiled into the app. Nothing is written to disk.
"""
import base64

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

key = Ed25519PrivateKey.generate()
raw = serialization.Encoding.Raw
private = key.private_bytes(raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())
public = key.public_key().public_bytes(raw, serialization.PublicFormat.Raw)
print("APDIO_SIGNING_KEY (secret):", base64.b64encode(private).decode())
print("Public key (for the app):  ", base64.b64encode(public).decode())
