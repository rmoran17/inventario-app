from flask import Flask, jsonify, render_template_string, request

app = Flask(__name__)

INVENTARIO = [
    {"id": 1, "producto": "Teclado", "stock": 25},
    {"id": 2, "producto": "Mouse", "stock": 40},
    {"id": 3, "producto": "Monitor", "stock": 12},
]

DASHBOARD = """
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Dashboard | Inventario App</title>
    <style>
        :root { font-family: Arial, sans-serif; color: #172033; background: #f3f6fb; }
        * { box-sizing: border-box; }
        body { margin: 0; }
        header { background: #172554; color: white; padding: 22px 6%; }
        header h1 { margin: 0 0 5px; font-size: 25px; }
        header p { margin: 0; color: #cbd5e1; }
        main { max-width: 1100px; margin: 28px auto; padding: 0 20px; }
        .cards { display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; }
        .card, .panel { background: white; border-radius: 12px; padding: 20px;
            box-shadow: 0 3px 14px #17255412; }
        .card span { color: #64748b; font-size: 14px; }
        .card strong { display: block; font-size: 30px; margin-top: 9px; color: #1d4ed8; }
        .panel { margin-top: 20px; }
        .panel h2 { margin: 0 0 16px; font-size: 19px; }
        .toolbar { display: flex; gap: 10px; flex-wrap: wrap; margin-bottom: 15px; }
        input { border: 1px solid #cbd5e1; border-radius: 7px; padding: 10px 12px;
            font: inherit; min-width: 180px; }
        button { border: 0; border-radius: 7px; padding: 10px 14px; cursor: pointer;
            color: white; background: #2563eb; font-weight: 600; }
        button:hover { filter: brightness(.92); }
        button.secondary { background: #64748b; padding: 7px 10px; }
        button.danger { background: #dc2626; padding: 7px 10px; }
        table { width: 100%; border-collapse: collapse; }
        th, td { padding: 12px 10px; border-bottom: 1px solid #e2e8f0; text-align: left; }
        th { color: #64748b; font-size: 13px; }
        .stock-low { color: #dc2626; font-weight: 700; }
        .stock-ok { color: #15803d; font-weight: 700; }
        .actions { display: flex; gap: 6px; }
        #message { min-height: 20px; color: #15803d; font-size: 14px; margin-top: 10px; }
        .empty { color: #64748b; text-align: center; }
        @media (max-width: 650px) {
            .cards { grid-template-columns: 1fr; }
            .table-wrap { overflow-x: auto; }
            table { min-width: 520px; }
        }
    </style>
</head>
<body>
<header>
    <h1>📦 Inventario App</h1>
    <p>Dashboard de control de productos — Desplegado en AWS EC2</p>
</header>
<main>
    <section class="cards">
        <div class="card"><span>Productos registrados</span><strong id="total">0</strong></div>
        <div class="card"><span>Unidades en inventario</span><strong id="units">0</strong></div>
        <div class="card"><span>Productos con poco stock</span><strong id="low">0</strong></div>
    </section>
    <section class="panel">
        <h2>Agregar producto</h2>
        <form class="toolbar" id="product-form">
            <input id="product-name" placeholder="Nombre del producto" required maxlength="60">
            <input id="product-stock" type="number" min="0" placeholder="Cantidad inicial" required>
            <button type="submit">+ Agregar</button>
        </form>
        <div id="message" role="status"></div>
    </section>
    <section class="panel">
        <h2>Listado de productos</h2>
        <div class="toolbar">
            <input id="search" placeholder="Buscar producto..." aria-label="Buscar producto">
        </div>
        <div class="table-wrap">
            <table>
                <thead><tr><th>ID</th><th>Producto</th><th>Stock</th><th>Estado</th><th>Acciones</th></tr></thead>
                <tbody id="product-list"></tbody>
            </table>
        </div>
    </section>
</main>
<script>
    let products = [];
    const list = document.getElementById('product-list');
    const message = document.getElementById('message');

    async function loadProducts() {
        const response = await fetch('/api/productos');
        products = await response.json();
        renderProducts();
    }

    function renderProducts() {
        const query = document.getElementById('search').value.toLowerCase();
        const filtered = products.filter(p => p.producto.toLowerCase().includes(query));
        document.getElementById('total').textContent = products.length;
        document.getElementById('units').textContent = products.reduce((sum, p) => sum + p.stock, 0);
        document.getElementById('low').textContent = products.filter(p => p.stock < 10).length;
        list.innerHTML = '';
        if (!filtered.length) {
            list.innerHTML = '<tr><td class="empty" colspan="5">No hay productos para mostrar.</td></tr>';
            return;
        }
        filtered.forEach(p => {
            const row = document.createElement('tr');
            const status = p.stock < 10 ? 'Stock bajo' : 'Disponible';
            const statusClass = p.stock < 10 ? 'stock-low' : 'stock-ok';
            row.innerHTML = `<td>${p.id}</td><td></td><td>${p.stock}</td>` +
                `<td class="${statusClass}">${status}</td>` +
                `<td><div class="actions"><button class="secondary" data-id="${p.id}" data-change="-1">−</button>` +
                `<button class="secondary" data-id="${p.id}" data-change="1">+</button></div></td>`;
            row.children[1].textContent = p.producto;
            list.appendChild(row);
        });
    }

    document.getElementById('product-form').addEventListener('submit', async event => {
        event.preventDefault();
        const producto = document.getElementById('product-name').value.trim();
        const stock = Number(document.getElementById('product-stock').value);
        const response = await fetch('/api/productos', {
            method: 'POST', headers: {'Content-Type': 'application/json'},
            body: JSON.stringify({producto, stock})
        });
        const data = await response.json();
        if (!response.ok) { message.textContent = data.error; return; }
        event.target.reset();
        message.textContent = 'Producto agregado correctamente.';
        await loadProducts();
    });

    list.addEventListener('click', async event => {
        const button = event.target.closest('button[data-id]');
        if (!button) return;
        const id = button.dataset.id;
        const change = Number(button.dataset.change);
        const product = products.find(p => p.id === Number(id));
        const stock = product.stock + change;
        if (stock < 0) { message.textContent = 'El stock no puede ser negativo.'; return; }
        const response = await fetch(`/api/productos/${id}`, {
            method: 'PATCH', headers: {'Content-Type': 'application/json'},
            body: JSON.stringify({stock})
        });
        if (response.ok) { message.textContent = 'Stock actualizado.'; await loadProducts(); }
    });

    document.getElementById('search').addEventListener('input', renderProducts);
    loadProducts();
</script>
</body>
</html>
"""


@app.route("/")
def home():
    return render_template_string(DASHBOARD)


@app.route("/api/status")
def status():
    return jsonify({"mensaje": "Sistema de inventario activo"})


@app.route("/api/productos", methods=["GET"])
def productos():
    return jsonify(INVENTARIO)


@app.route("/api/productos", methods=["POST"])
def agregar_producto():
    data = request.get_json(silent=True) or {}
    nombre = data.get("producto", "").strip()
    stock = data.get("stock")
    if not nombre or not isinstance(stock, int) or isinstance(stock, bool) or stock < 0:
        return jsonify({"error": "Ingresa un nombre y un stock válido (0 o más)."}), 400
    nuevo = {
        "id": max((p["id"] for p in INVENTARIO), default=0) + 1,
        "producto": nombre,
        "stock": stock,
    }
    INVENTARIO.append(nuevo)
    return jsonify(nuevo), 201


@app.route("/api/productos/<int:producto_id>", methods=["PATCH"])
def actualizar_producto(producto_id):
    data = request.get_json(silent=True) or {}
    stock = data.get("stock")
    if not isinstance(stock, int) or isinstance(stock, bool) or stock < 0:
        return jsonify({"error": "El stock debe ser un entero igual o mayor que cero."}), 400
    for producto in INVENTARIO:
        if producto["id"] == producto_id:
            producto["stock"] = stock
            return jsonify(producto)
    return jsonify({"error": "Producto no encontrado."}), 404


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
