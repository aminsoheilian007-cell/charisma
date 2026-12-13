import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PerfumeShopApp());
}

class PerfumeShopApp extends StatelessWidget {
  const PerfumeShopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'عطرینو | انبار و صندوق',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.purple),
        useMaterial3: true,
      ),
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        );
      },
      home: const PerfumeHomePage(),
    );
  }
}

class PerfumeHomePage extends StatefulWidget {
  const PerfumeHomePage({super.key});

  @override
  State<PerfumeHomePage> createState() => _PerfumeHomePageState();
}

class _PerfumeHomePageState extends State<PerfumeHomePage> {
  Database? _db;
  List<Map<String, dynamic>> _products = [];
  final Map<int, int> _cart = {}; // id -> count
  int _customerPoints = 150; // امتیاز باشگاه مشتریان

  @override
  void initState() {
    super.initState();
    _initDatabase();
  }

  Future<void> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'perfume_shop.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT,
            category TEXT,
            price REAL,
            stock INTEGER
          )
        ''');
        // درج داده‌های نمونه
        await db.insert('products', {'name': 'ادکلن بلو دی شانل (اسپری)', 'category': 'ادکلن شرکتی', 'price': 1250000, 'stock': 15});
        await db.insert('products', {'name': 'اسانس گرمی تام فورد (گرم)', 'category': 'اسانس روغنی', 'price': 18000, 'stock': 500});
        await db.insert('products', {'name': 'ادکلن ساواج دیور', 'category': 'ادکلن شرکتی', 'price': 1400000, 'stock': 8});
        await db.insert('products', {'name': 'اسانس گرمی اونتوس کرید (گرم)', 'category': 'اسانس روغنی', 'price': 22000, 'stock': 350});
      },
    );
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    if (_db == null) return;
    final data = await _db!.query('products');
    setState(() {
      _products = data;
    });
  }

  void _addToCart(int id) {
    setState(() {
      _cart[id] = (_cart[id] ?? 0) + 1;
    });
  }

  void _removeFromCart(int id) {
    setState(() {
      if (_cart.containsKey(id)) {
        _cart[id] = _cart[id]! - 1;
        if (_cart[id]! <= 0) {
          _cart.remove(id);
        }
      }
    });
  }

  double _calculateTotal() {
    double total = 0;
    _cart.forEach((id, qty) {
      final product = _products.firstWhere((p) => p['id'] == id, orElse: () => {});
      if (product.isNotEmpty) {
        total += (product['price'] as num) * qty;
      }
    });
    return total;
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    
    // کسر از انبار دیتابیس
    for (var entry in _cart.entries) {
      final id = entry.key;
      final qty = entry.value;
      final product = _products.firstWhere((p) => p['id'] == id);
      int currentStock = product['stock'] as int;
      int newStock = currentStock - qty;
      if (newStock < 0) newStock = 0;

      await _db!.update(
        'products',
        {'stock': newStock},
        where: 'id = ?',
        whereArgs: [id],
      );
    }

    setState(() {
      _customerPoints += 20; // پاداش خرید در باشگاه مشتریان
      _cart.clear();
    });

    await _loadProducts();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('فاکتور با موفقیت ثبت شد و از انبار کسر گردید! (+۲۰ امتیاز)'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double total = _calculateTotal();

    return Scaffold(
      appBar: AppBar(
        title: const Text('سیستم جامع فروشگاه عطر (عطرینو)'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(
                'امتیاز مشتری: $_customerPoints ⭐️',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          )
        ],
      ),
      body: Row(
        children: [
          // بخش فهرست محصولات و انبار
          Expanded(
            flex: 3,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Text('فهرست محصولات انبار (ادکلن و اسانس)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: _products.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : ListView.builder(
                          itemCount: _products.length,
                          itemBuilder: (context, index) {
                            final p = _products[index];
                            final int stock = p['stock'];
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: ListTile(
                                title: Text(p['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('دسته‌بندی: ${p['category']} | قیمت: ${p['price']} تومان\nموجودی انبار: $stock'),
                                isThreeLine: true,
                                trailing: ElevatedButton.icon(
                                  onPressed: stock > 0 ? () => _addToCart(p['id']) : null,
                                  icon: const Icon(Icons.add_shopping_cart, size: 18),
                                  label: const Text('افزودن'),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          // بخش صندوق POS و سبد خرید
          Expanded(
            flex: 2,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('صندوق فروش (POS)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: _cart.isEmpty
                      ? const Center(child: Text('هنوز کالایی انتخاب نشده'))
                      : ListView(
                          children: _cart.entries.map((entry) {
                            final id = entry.key;
                            final qty = entry.value;
                            final product = _products.firstWhere((p) => p['id'] == id, orElse: () => {});
                            if (product.isEmpty) return const SizedBox.shrink();
                            double itemTotal = (product['price'] as num) * qty;
                            return ListTile(
                              title: Text(product['name']),
                              subtitle: Text('$qty عدد × ${product['price']} = $itemTotal تومان'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline),
                                    onPressed: () => _removeFromCart(id),
                                  ),
                                  Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () => _addToCart(id),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      const Text('جمع کل:', style: TextStyle(fontSize: 18)),
                      const Spacer(),
                      Text('$total تومان', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.purple)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _cart.isEmpty ? null : _checkout,
                      icon: const Padding(
                        padding: EdgeInsets.all(4.0),
                        child: Icon(Icons.point_of_sale),
                      ),
                      label: const Padding(
                        padding: EdgeInsets.all(12.0),
                        child: Text('ثبت فروش و صدور فاکتور', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
