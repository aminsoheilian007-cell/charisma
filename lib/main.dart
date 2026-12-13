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
      title: 'سامانه مدیریت عطر',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  Database? _db;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initDb();
  }

  Future<void> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'perfume_shop.db');

    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, v) async {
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
          'stock': 10.0,
          'min_stock': 2.0
        });
        await db.insert('products', {
          'name': 'اسانس روغنی بلو د شنل',
          'type': 'gram',
          'category': 'اسانس',
          'purchase_price': 25000.0,
          'sale_price': 45000.0,
          'stock': 500.0,
          'min_stock': 50.0
        });
        await db.insert('customers', {
          'name': 'مشتری عمومی (حضوری)',
          'phone': '09000000000',
          'preferred_scent': 'تلخ و خنک',
          'points': 0
        });
      },
    );

    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _db == null) {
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
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.point_of_sale),
                label: Text('صندوق'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory),
                label: Text('انبار'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.people),
                label: Text('مشتریان'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.receipt),
                label: Text('فاکتورها'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: pages[_currentIndex]),
        ],
      ),
    );
  }
}

// ۱. ماژول صندوق فروش (POS)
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
  String paymentType = 'کارت‌خوان';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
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

  void addToCart(Map<String, dynamic> prod, double qty) {
    final stock = (prod['stock'] as num).toDouble();
    if (qty > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('موجودی انبار کافی نیست!'), backgroundColor: Colors.red),
      );
      return;
    }
    final index = cart.indexWhere((element) => element['id'] == prod['id']);
    if (index >= 0) {
      cart[index]['qty'] += qty;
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

  Future<void> checkout() async {
    if (cart.isEmpty) return;
    final now = DateTime.now().toString().substring(0, 19);
    final disc = double.tryParse(discountCtrl.text) ?? 0.0;

    final invId = await widget.db.insert('invoices', {
      'customer_name': selectedCustomer?['name'] ?? 'مشتری',
      'total_amount': subtotal,
      'discount': disc,
      'final_amount': finalTotal,
      'payment_type': paymentType,
      'date_time': now,
    });

    for (var item in cart) {
      await widget.db.insert('invoice_items', {
        'invoice_id': invId,
        'product_name': item['name'],
        'quantity': item['qty'],
        'unit_price': item['price'],
        'total_price': item['price'] * item['qty'],
      });

      await widget.db.rawUpdate(
        'UPDATE products SET stock = stock - ? WHERE id = ?',
        [item['qty'], item['id']],
      );
    }

    cart.clear();
    discountCtrl.text = '0';
    load();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ثبت موفق'),
        content: Text('فاکتور با موفقیت ثبت شد.\nمبلغ نهایی: $finalTotal تومان'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تایید'))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صندوق فروش عطر و ادکلن')),
      body: Row(
        children: [
          Expanded(
            flex: 3,
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: products.length,
              itemBuilder: (ctx, i) {
                final p = products[i];
                final isGram = p['type'] == 'gram';
                return Card(
                  child: ListTile(
                    title: Text(p['name']),
                    subtitle: Text('موجودی: ${p['stock']} ${isGram ? "گرم" : "عدد"} | قیمت: ${p['sale_price']} تومان'),
                    trailing: FilledButton(
                      onPressed: () {
                        if (isGram) {
                          _askGram(p);
                        } else {
                          addToCart(p, 1.0);
                        }
                      },
                      child: Text(isGram ? 'توزین' : 'افزودن'),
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
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Text('سبد خرید جاری', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const Divider(),
                  Expanded(
                    child: ListView.builder(
                      itemCount: cart.length,
                      itemBuilder: (ctx, i) {
                        final item = cart[i];
                        return ListTile(
                          title: Text(item['name']),
                          subtitle: Text('${item['qty']} × ${item['price']}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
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
                    const Text('قابل پرداخت:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('$finalTotal تومان', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.purple)),
                  ]),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: checkout,
                    child: const Text('ثبت نهایی فاکتور'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _askGram(Map<String, dynamic> p) {
    final ctrl = TextEditingController(text: '10');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('وزن اسانس (${p['name']})'),
        content: TextField(controller: ctrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'وزن به گرم')),
        actions: [
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text);
              if (val != null && val > 0) {
                Navigator.pop(ctx);
                addToCart(p, val);
              }
            },
            child: const Text('افزودن'),
          )
        ],
      ),
    );
  }
}

// ۲. ماژول انبارداری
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
    load();
  }

  Future<void> load() async {
    final res = await widget.db.query('products');
    setState(() => items = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت انبار')),
      body: ListView.builder(
        itemCount: items.length,
        itemBuilder: (ctx, i) {
          final it = items[i];
          final isGram = it['type'] == 'gram';
          return ListTile(
            title: Text(it['name']),
            subtitle: Text('موجودی: ${it['stock']} ${isGram ? "گرم" : "عدد"} | قیمت فروش: ${it['sale_price']} تومان'),
          );
        },
      ),
    );
  }
}

// ۳. ماژول باشگاه مشتریان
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
    load();
  }

  Future<void> load() async {
    final res = await widget.db.query('customers');
    setState(() => list = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('باشگاه مشتریان')),
      body: ListView.builder(
        itemCount: list.length,
        itemBuilder: (ctx, i) => ListTile(
          title: Text(list[i]['name']),
          subtitle: Text('تلفن: ${list[i]['phone']} | سلیقه: ${list[i]['preferred_scent']}'),
        ),
      ),
    );
  }
}

// ۴. ماژول سوابق فاکتورها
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
    load();
  }

  Future<void> load() async {
    final res = await widget.db.query('invoices');
    setState(() => list = res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سوابق فاکتورها')),
      body: ListView.builder(
        itemCount: list.length,
        itemBuilder: (ctx, i) => ListTile(
          title: Text('فاکتور #${list[i]['id']} - ${list[i]['customer_name']}'),
          subtitle: Text('مبلغ: ${list[i]['final_amount']} تومان | تاریخ: ${list[i]['date_time']}'),
        ),
      ),
    );
  }
}
