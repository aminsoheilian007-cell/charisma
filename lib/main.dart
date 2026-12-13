import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PerfumeApp());
}

class PerfumeApp extends StatelessWidget {
  const PerfumeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سامانه مدیریت عطرینو',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.light,
        ),
      ),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  Database? _db;
  bool _isInit = true;

  @override
  void initState() {
    super.initState();
    _initDb();
  }

  Future<void> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'perfume_store_pro.db');

    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            category TEXT,
            purchase_price REAL,
            sale_price REAL,
            stock REAL,
            min_stock REAL
          )
        ''');

        await db.execute('''
          CREATE TABLE customers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT UNIQUE,
            preferred_scent TEXT,
            points INTEGER DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE invoices (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            customer_name TEXT,
            total_amount REAL,
            discount REAL,
            final_amount REAL,
            payment_type TEXT,
            date_time TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE invoice_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            invoice_id INTEGER,
            product_name TEXT,
            quantity REAL,
            unit_price REAL,
            total_price REAL
          )
        ''');

        await db.insert('products', {
          'name': 'ادکلن تام فورد بلک ارکید',
          'type': 'box',
          'category': 'ادکلن',
          'purchase_price': 5000000.0,
          'sale_price': 7500000.0,
          'stock': 12.0,
          'min_stock': 2.0
        });
        await db.insert('products', {
          'name': 'اسانس روغنی بلو د شنل',
          'type': 'gram',
          'category': 'اسانس',
          'purchase_price': 25000.0,
          'sale_price': 45000.0,
          'stock': 600.0,
          'min_stock': 50.0
        });
        await db.insert('customers', {
          'name': 'مشتری آزاد (حضوری)',
          'phone': '09000000000',
          'preferred_scent': 'تلخ و خنک',
          'points': 5
        });
      },
    );

    setState(() => _isInit = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isInit || _db == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pages = [
      PosPage(db: _db!),
      InventoryPage(db: _db!),
      CustomersPage(db: _db!),
      InvoicesPage(db: _db!),
    ];

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _currentIndex,
            onDestinationSelected: (i) => setState(() => _currentIndex = i),
            labelType: NavigationRailLabelType.all,
            backgroundColor: const Color(0xFF1E1B4B),
            selectedIconTheme: const IconThemeData(color: Colors.white),
            unselectedIconTheme: const IconThemeData(color: Colors.white60),
            selectedLabelTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            unselectedLabelTextStyle: const TextStyle(color: Colors.white60),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.point_of_sale), label: Text('صندوق')),
              NavigationRailDestination(icon: Icon(Icons.inventory_2), label: Text('انبار')),
              NavigationRailDestination(icon: Icon(Icons.people), label: Text('مشتریان')),
              NavigationRailDestination(icon: Icon(Icons.receipt_long), label: Text('فاکتورها')),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: pages[_currentIndex]),
        ],
      ),
    );
  }
}

// ---------------------- POS ----------------------
class PosPage extends StatefulWidget {
  final Database db;
  const PosPage({super.key, required this.db});

  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> customers = [];
  Map<String, dynamic>? selectedCustomer;
  final List<Map<String, dynamic>> cart = [];
  final TextEditingController discountCtrl = TextEditingController(text: '0');
  String paymentMethod = 'کارت‌خوان';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await widget.db.query('products');
    final c = await widget.db.query('customers');
    setState(() {
      products = p;
      customers = c;
      if (c.isNotEmpty && selectedCustomer == null) {
        selectedCustomer = c.first;
      }
    });
  }

  void _addToCart(Map<String, dynamic> prod, double qty) {
    final stock = (prod['stock'] as num).toDouble();
    if (qty > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('موجودی انبار کافی نیست!'), backgroundColor: Colors.red),
      );
      return;
    }
    final idx = cart.indexWhere((e) => e['id'] == prod['id']);
    if (idx >= 0) {
      cart[idx]['qty'] += qty;
    } else {
      cart.add({
        'id': prod['id'],
        'name': prod['name'],
        'type': prod['type'],
        'price': (prod['sale_price'] as num).toDouble(),
        'qty': qty,
      });
    }
    setState(() {});
  }

  double get subtotal => cart.fold(0.0, (sum, item) => sum + (item['price'] * item['qty']));
  double get finalTotal {
    final disc = double.tryParse(discountCtrl.text) ?? 0.0;
    return (subtotal - disc) > 0 ? (subtotal - disc) : 0.0;
  }

  Future<void> _checkout() async {
    if (cart.isEmpty) return;
    final now = DateTime.now().toString().substring(0, 19);
    final disc = double.tryParse(discountCtrl.text) ?? 0.0;

    await widget.db.transaction((txn) async {
      final invId = await txn.insert('invoices', {
        'customer_name': selectedCustomer?['name'] ?? 'مشتری آزاد',
        'total_amount': subtotal,
        'discount': disc,
        'final_amount': finalTotal,
        'payment_type': paymentMethod,
        'date_time': now,
      });

      for (var item in cart) {
        await txn.insert('invoice_items', {
          'invoice_id': invId,
          'product_name': item['name'],
          'quantity': item['qty'],
          'unit_price': item['price'],
          'total_price': item['price'] * item['qty'],
        });

        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [item['qty'], item['id']],
        );
      }
    });

    cart.clear();
    discountCtrl.text = '0';
    _load();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ثبت موفق فاکتور'),
        content: Text('مبلغ نهایی: $finalTotal تومان\nفاکتور با موفقیت در سیستم ثبت شد.'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تایید'))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('صندوق فروش POS'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<int>(
              value: selectedCustomer?['id'],
              hint: const Text('انتخاب مشتری'),
              items: customers.map((c) {
                return DropdownMenuItem<int>(
                  value: c['id'] as int,
                  child: Text('${c['name']} (${c['points']} امتیاز)'),
                );
              }).toList(),
              onChanged: (id) {
                setState(() {
                  selectedCustomer = customers.firstWhere((c) => c['id'] == id);
                });
              },
            ),
          )
        ],
      ),
      body: Row(
        children: [
          Expanded(
            flex: 3,
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 2.3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: products.length,
              itemBuilder: (ctx, i) {
                final p = products[i];
                final isGram = p['type'] == 'gram';
                return Card(
                  child: InkWell(
                    onTap: () {
                      if (isGram) {
                        _showScaleDialog(p);
                      } else {
                        _addToCart(p, 1.0);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(p['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('${p['sale_price']} تومان', style: const TextStyle(color: Colors.grey)),
                          Text('موجودی: ${p['stock']} ${isGram ? "گرم" : "عدد"}', style: const TextStyle(fontSize: 11, color: Colors.indigo)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 2,
            child: Container(
              color: Colors.grey.shade50,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('سبد خرید جاری', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const Divider(),
                  Expanded(
                    child: cart.isEmpty
                        ? const Center(child: Text('سبد خالی است'))
                        : ListView.builder(
                            itemCount: cart.length,
                            itemBuilder: (ctx, i) {
                              final item = cart[i];
                              return ListTile(
                                dense: true,
                                title: Text(item['name']),
                                subtitle: Text('${item['qty']} × ${item['price']}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red, size: 18),
                                  onPressed: () => setState(() => cart.removeAt(i)),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('جمع کل:'),
                    Text('$subtotal تومان'),
                  ]),
                  TextField(
                    controller: discountCtrl,
                    decoration: const InputDecoration(labelText: 'تخفیف (تومان)'),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('مبلغ قابل پرداخت:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('$finalTotal تومان', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo)),
                  ]),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _checkout,
                    child: const Text('ثبت نهایی و صدور فاکتور'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showScaleDialog(Map<String, dynamic> product) {
    final ctrl = TextEditingController(text: '15');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('وزن‌کشی اسانس: ${product['name']}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'مقدار به گرم'),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text);
              if (val != null && val > 0) {
                Navigator.pop(ctx);
                _addToCart(product, val);
              }
            },
            child: const Text('افزودن به سبد'),
          )
        ],
      ),
    );
  }
}

// ---------------------- Inventory ----------------------
class InventoryPage extends StatefulWidget {
  final Database db;
  const InventoryPage({super.key, required this.db});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await widget.db.query('products', orderBy: 'id DESC');
    setState(() => items = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت انبار عطر و ملزومات')),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: items.length,
        itemBuilder: (ctx, i) {
          final it = items[i];
          final isGram = it['type'] == 'gram';
          return Card(
            child: ListTile(
              title: Text(it['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('موجودی: ${it['stock']} ${isGram ? "گرم" : "عدد"} | قیمت فروش: ${it['sale_price']} تومان'),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------- CRM ----------------------
class CustomersPage extends StatefulWidget {
  final Database db;
  const CustomersPage({super.key, required this.db});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  List<Map<String, dynamic>> list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await widget.db.query('customers', orderBy: 'points DESC');
    setState(() => list = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('باشگاه مشتریان CRM')),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: list.length,
        itemBuilder: (ctx, i) => Card(
          child: ListTile(
            title: Text(list[i]['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('تلفن: ${list[i]['phone']} | سلیقه بویایی: ${list[i]['preferred_scent']}'),
            trailing: Chip(label: Text('${list[i]['points']} امتیاز')),
          ),
        ),
      ),
    );
  }
}

// ---------------------- Invoices ----------------------
class InvoicesPage extends StatefulWidget {
  final Database db;
  const InvoicesPage({super.key, required this.db});

  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  List<Map<String, dynamic>> list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await widget.db.query('invoices', orderBy: 'id DESC');
    setState(() => list = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سوابق فاکتورهای صادر شده')),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: list.length,
        itemBuilder: (ctx, i) => Card(
          child: ListTile(
            title: Text('فاکتور #${list[i]['id']} - ${list[i]['customer_name']}'),
            subtitle: Text('مبلغ: ${list[i]['final_amount']} تومان | تاریخ: ${list[i]['date_time']}'),
          ),
        ),
      ),
    );
  }
}
