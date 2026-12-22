from app.main import app


def test_endpoint_status():
    cliente = app.test_client()
    r = cliente.get("/api/status")
    assert r.status_code == 200
    assert r.get_json()["mensaje"] == "Sistema de inventario activo"


def test_pagina_principal():
    r = app.test_client().get("/")
    assert r.status_code == 200
    assert b"Inventario" in r.data


def test_listado_productos():
    r = app.test_client().get("/api/productos")
    assert r.status_code == 200
    assert len(r.get_json()) >= 1


def test_dashboard_interactivo():
    r = app.test_client().get("/")
    assert r.status_code == 200
    assert b"Dashboard de control de productos" in r.data
    assert b"Agregar producto" in r.data


def test_agregar_producto():
    cliente = app.test_client()
    r = cliente.post(
        "/api/productos",
        json={"producto": "Producto de prueba", "stock": 5},
    )
    assert r.status_code == 201
    assert r.get_json()["producto"] == "Producto de prueba"


def test_actualizar_stock():
    cliente = app.test_client()
    r = cliente.patch("/api/productos/1", json={"stock": 30})
    assert r.status_code == 200
    assert r.get_json()["stock"] == 30
