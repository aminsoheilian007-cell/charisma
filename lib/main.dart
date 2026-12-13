import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PerfumeBusinessApp());
}

class PerfumeBusinessApp extends StatelessWidget {
  const PerfumeBusinessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سامانه مدیریت تخصصی فروشگاه عطر',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF673AB7),
          brightness: Brightness.light,
        ),
        fontFamily: 'Tahoma',
      ),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const MainLayoutScreen(),
    );
  }
}

class MainLayoutScreen extends StatefulWidget {
  const MainLayoutScreen({super.key});

  @override
  State<MainLayoutScreen> createState() => _MainLayoutScreenState();
}

class _MainLayoutScreenState extends State<MainLayoutScreen> {
  int _selectedIndex = 0;
  Database? _database;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _setupDatabase();
  }

  Future<void> _setupDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'perfume_enterprise.db');

    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        // جدول محصولات (انبار دو منظوره)
        await db.execute('''
          CREATE TABLE products (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            type TEXT NOT NULL, -- 'box' (ادکلن جعبه‌ای) یا 'gram' (اسانس گرمی) یا 'accessory' (شیشه/ملزومات)
            category TEXT,
            purchase_price REAL,
            sale_price REAL,
            stock REAL, -- پشتیبانی از اعشار برای وزن دقیق اسانس
            min_stock REAL
          )
        ''');

        // جدول مشتریان و CRM
        await db.execute('''
          CREATE TABLE customers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT UNIQUE,
            preferred_scent TEXT,
            points INTEGER DEFAULT 0,
            created_at TEXT
          )
        ''');

        // جدول فاکتورها
        await db.execute('''
          CREATE TABLE invoices (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            customer_id INTEGER,
            customer_name TEXT,
            total_amount REAL,
            discount_amount REAL,
            final_amount REAL,
            payment_type TEXT,
            date_time TEXT
          )
        ''');

        // جدول جزئیات فاکتور
        await db.execute('''
          CREATE TABLE invoice_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            invoice_id INTEGER,
            product_id INTEGER,
            product_name TEXT,
            quantity REAL,
            unit_price REAL,
            total_price REAL
          )
        ''');

        // داده‌های اولیه نمونه
        await db.insert('products', {
          'name': 'ادکلن کرید اونتوس ۱۰۰ میل (اورجینال)',
          'type': 'box',
          'category': 'ادکلن پلمپ',
          'purchase_price': 12000000,
          'sale_price': 15500000,
          'stock': 5,
          'min_stock': 2,
        });
        await db.insert('products', {
          'name': 'اسانس خالص مگاماره اورتو پاریسی (سوئیسی)',
          'type': 'gram',
          'category': 'اسانس روغنی',
          'purchase_price': 22000,
          'sale_price': 38000,
          'stock': 450.5,
          'min_stock': 50.0,
        });
        await db.insert('products', {
          'name': 'شیشه اسپری ۳۰ میل کریستال لوکس',
          'type': 'accessory',
          'category': 'ملزومات',
          'purchase_price': 25000,
          'sale_price': 45000,
          'stock': 60,
          'min_stock': 15,
        });

        await db.insert('customers', {
          'name': 'مشتری پیش‌فرض (حضوری)',
          'phone': '09000000000',
          'preferred_scent': 'خنک و تلخ',
          'points': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      },
    );

    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _database == null) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('در حال بارگذاری سیستم جامع انبارداری و فروش...'),
            ],
          ),
        ),
      );
    }

    final screens = [
      PosSaleScreen(db: _database!),
      InventoryScreen(db: _database!),
      CustomerCrmScreen(db: _database!),
      InvoiceHistoryScreen(db: _database!),
    ];

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) => setState(() => _selectedIndex = index),
            labelType: NavigationRailLabelType.all,
            leading: const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Icon(Icons.storefront, size: 36, color: Color(0xFF673AB7)),
            ),
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.point_of_sale_outlined),
                selectedIcon: Icon(Icons.point_of_sale),
                label: Text('صندوق فروش'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: Text('انبارداری'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: Text('مشتریان'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: Text('فاکتورها'),
              ),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(child: screens[_selectedIndex]),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// ۱. ماژول صندوق و صدور فاکتور (POS)
// -------------------------------------------------------------
class PosSaleScreen extends StatefulWidget {
  final Database db;
  const PosSaleScreen({super.key, required this.db});

  @override
  State<PosSaleScreen> createState() => _PosSaleScreenState();
}

class _PosSaleScreenState extends State<PosSaleScreen> {
  List<Map<String, dynamic>> _allProducts = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  List<Map<String, dynamic>> _customers = [];
  Map<String, dynamic>? _selectedCustomer;

  final List<Map<String, dynamic>> _cartItems = [];
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _discountController = TextEditingController(text: '0');
  String _paymentMethod = 'کارت‌خوان';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prods = await widget.db.query('products');
    final custs = await widget.db.query('customers');
    setState(() {
      _allProducts = prods;
      _filteredProducts = prods;
      _customers = custs;
      if (_customers.isNotEmpty && _selectedCustomer == null) {
        _selectedCustomer = _customers.first;
      }
    });
  }

  void _filterProducts(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredProducts = _allProducts;
      } else {
        _filteredProducts = _allProducts
            .where((p) => (p['name'] as String).toLowerCase().contains(query.toLowerCase()))
            .toList();
      }
    });
  }

  void _addItemToCart(Map<String, dynamic> product, double qty) {
    final existingIndex = _cartItems.indexWhere((item) => item['id'] == product['id']);
    final double currentStock = (product['stock'] as num).toDouble();

    if (existingIndex >= 0) {
      final double newQty = _cartItems[existingIndex]['qty'] + qty;
      if (newQty > currentStock) {
        _showError('موجودی انبار کافی نیست! موجودی: $currentStock');
        return;
      }
      setState(() {
        _cartItems[existingIndex]['qty'] = newQty;
      });
    } else {
      if (qty > currentStock) {
        _showError('موجودی انبار کافی نیست!');
        return;
      }
      setState(() {
        _cartItems.add({
          'id': product['id'],
          'name': product['name'],
          'type': product['type'],
          'price': (product['sale_price'] as num).toDouble(),
          'qty': qty,
        });
      });
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red),
    );
  }

  double get _subtotal {
    return _cartItems.fold(0.0, (sum, item) => sum + (item['price'] * item['qty']));
  }

  double get _finalTotal {
    final discount = double.tryParse(_discountController.text) ?? 0.0;
    final res = _subtotal - discount;
    return res > 0 ? res : 0.0;
  }

  Future<void> _completeCheckout() async {
    if (_cartItems.isEmpty) {
      _showError('سبد خرید خالی است!');
      return;
    }

    final double discount = double.tryParse(_discountController.text) ?? 0.0;
    final now = DateTime.now().toString().substring(0, 19);

    // ثبت فاکتور
    final invoiceId = await widget.db.insert('invoices', {
      'customer_id': _selectedCustomer?['id'] ?? 1,
      'customer_name': _selectedCustomer?['name'] ?? 'مشتری حضوری',
      'total_amount': _subtotal,
      'discount_amount': discount,
      'final_amount': _finalTotal,
      'payment_type': _paymentMethod,
      'date_time': now,
    });

    // ثبت اقلام فاکتور و کسر خودکار از انبار
    for (var item in _cartItems) {
      await widget.db.insert('invoice_items', {
        'invoice_id': invoiceId,
        'product_id': item['id'],
        'product_name': item['name'],
        'quantity': item['qty'],
        'unit_price': item['price'],
        'total_price': item['price'] * item['qty'],
      });

      // کاهش موجودی انبار
      await widget.db.rawUpdate(
        'UPDATE products SET stock = stock - ? WHERE id = ?',
        [item['qty'], item['id']],
      );
    }

    // افزایش امتیاز باشگاه مشتریان (هر ۱۰۰ هزار تومان ۱ امتیاز)
    if (_selectedCustomer != null && _selectedCustomer!['id'] != 1) {
      final earnedPoints = (_finalTotal / 100000).floor();
      await widget.db.rawUpdate(
        'UPDATE customers SET points = points + ? WHERE id = ?',
        [earnedPoints, _selectedCustomer!['id']],
      );
    }

    setState(() {
      _cartItems.clear();
      _discountController.text = '0';
    });

    await _loadData();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text('فاکتور صادر شد'),
          ],
        ),
        content: Text('شماره فاکتور: $invoiceId\nمبلغ نهایی: ${_formatMoney(_finalTotal)} تومان\nموجودی انبار به‌روزرسانی شد.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('تایید و چاپ فاکتور'),
          ),
        ],
      ),
    );
  }

  String _formatMoney(double amount) {
    return amount.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('صندوق فروش و ثبت فاکتور عطر'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: DropdownButton<int>(
              value: _selectedCustomer?['id'],
              hint: const Text('انتخاب مشتری'),
              items: _customers.map((c) {
                return DropdownMenuItem<int>(
                  value: c['id'] as int,
                  child: Text('${c['name']} (${c['points']} امتیاز)'),
                );
              }).toList(),
              onChanged: (id) {
                setState(() {
                  _selectedCustomer = _customers.firstWhere((c) => c['id'] == id);
                });
              },
            ),
          )
        ],
      ),
      body: Row(
        children: [
          // ستون محصولات انبار
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: _filterProducts,
                    decoration: const InputDecoration(
                      hintText: 'جستجوی نام عطر، اسانس یا ملزومات...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _filteredProducts.length,
                      itemBuilder: (ctx, idx) {
                        final p = _filteredProducts[idx];
                        final isGram = p['type'] == 'gram';
                        final double stock = (p['stock'] as num).toDouble();
                        return Card(
                          elevation: 1,
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: isGram ? Colors.amber.shade100 : Colors.purple.shade100,
                              child: Icon(isGram ? Icons.water_drop : Icons.inventory_2, color: isGram ? Colors.amber.shade900 : Colors.purple),
                            ),
                            title: Text(p['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              'قیمت: ${_formatMoney((p['sale_price'] as num).toDouble())} تومان | موجودی: $stock ${isGram ? "گرم" : "عدد"}',
                            ),
                            trailing: ElevatedButton.icon(
                              onPressed: stock <= 0
                                  ? null
                                  : () {
                                      if (isGram) {
                                        _showGramDialog(p);
                                      } else {
                                        _addItemToCart(p, 1.0);
                                      }
                                    },
                              icon: const Icon(Icons.add_shopping_cart, size: 16),
                              label: Text(isGram ? 'توزین و افزودن' : 'افزودن'),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          // ستون فاکتور جاری
          Expanded(
            flex: 2,
            child: Container(
              color: Colors.grey.shade50,
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('اقلام فاکتور جاری', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _cartItems.isEmpty
                        ? const Center(child: Text('کالایی انتخاب نشده است'))
                        : ListView.separated(
                            itemCount: _cartItems.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final item = _cartItems[i];
                              final isGram = item['type'] == 'gram';
                              return ListTile(
                                dense: true,
                                title: Text(item['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('${item['qty']} ${isGram ? "گرم" : "عدد"} × ${_formatMoney(item['price'])}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${_formatMoney(item['price'] * item['qty'])} ت'),
                                    IconButton(
                                      icon: const Icon(Icons.delete, color: Colors.red, size: 18),
                                      onPressed: () => setState(() => _cartItems.removeAt(i)),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(thickness: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('جمع کل اقلام:'),
                      Text('${_formatMoney(_subtotal)} تومان', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('تخفیف (تومان):'),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: _discountController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('مبلغ قابل پرداخت:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.purple)),
                      Text('${_formatMoney(_finalTotal)} تومان', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.purple)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _paymentMethod,
                    decoration: const InputDecoration(labelText: 'روش پرداخت', border: OutlineInputBorder(), isDense: true),
                    items: ['کارت‌خوان', 'نقدی', 'کارت به کارت', 'نسیه/اعتباری']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (val) => setState(() => _paymentMethod = val!),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: _completeCheckout,
                    icon: const Icon(Icons.receipt),
                    label: const Text('ثبت نهایی و صدور فاکتور', style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showGramDialog(Map<String, dynamic> product) {
    final qtyController = TextEditingController(text: '10');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('توزین اسانس: ${product['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('موجودی مخزن: ${(product['stock'] as num).toDouble()} گرم'),
            const SizedBox(height: 12),
            TextField(
              controller: qtyController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'وزن درخواستی به گرم (مثلاً ۲۵.۵)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
            onPressed: () {
              final double? val = double.tryParse(qtyController.text);
              if (val != null && val > 0) {
                Navigator.pop(ctx);
                _addItemToCart(product, val);
              }
            },
            child: const Text('افزودن به فاکتور'),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// ۲. ماژول انبارداری دوگانه (ادکلن پلمپ و اسانس گرمی)
// -------------------------------------------------------------
class InventoryScreen extends StatefulWidget {
  final Database db;
  const InventoryScreen({super.key, required this.db});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Map<String, dynamic>> _products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final res = await widget.db.query('products', orderBy: 'id DESC');
    setState(() => _products = res);
  }

  void _openAddEditProductDialog([Map<String, dynamic>? item]) {
    final nameCtrl = TextEditingController(text: item?['name'] ?? '');
    final catCtrl = TextEditingController(text: item?['category'] ?? 'ادکلن');
    final pPriceCtrl = TextEditingController(text: item?['purchase_price']?.toString() ?? '');
    final sPriceCtrl = TextEditingController(text: item?['sale_price']?.toString() ?? '');
    final stockCtrl = TextEditingController(text: item?['stock']?.toString() ?? '');
    final minStockCtrl = TextEditingController(text: item?['min_stock']?.toString() ?? '5');
    String type = item?['type'] ?? 'box';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(item == null ? 'ثبت کالای جدید در انبار' : 'ویرایش موجودی کالا'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'نام دقیق عطر یا کالا')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'نوع کالا (سیستم انبارداری)'),
                  items: const [
                    DropdownMenuItem(value: 'box', child: Text('ادکلن شرکتی/اورجینال (شمارش عددی)')),
                    DropdownMenuItem(value: 'gram', child: Text('اسانس گرمی (توزین به گرم)')),
                    DropdownMenuItem(value: 'accessory', child: Text('شیشه و لوازم جانبی (عدد)')),
                  ],
                  onChanged: (val) => setDlgState(() => type = val!),
                ),
                const SizedBox(height: 8),
                TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'دسته‌بندی (مثلاً تلخ، خنک، ادکلن زنانه)')),
                const SizedBox(height: 8),
                TextField(controller: pPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'قیمت خرید (تومان)')),
                const SizedBox(height: 8),
                TextField(controller: sPriceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'قیمت فروش (تومان)')),
                const SizedBox(height: 8),
                TextField(controller: stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'موجودی انبار (تعداد یا گرم)')),
                const SizedBox(height: 8),
                TextField(controller: minStockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'حداقل موجودی هشدار')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
            FilledButton(
              onPressed: () async {
                final data = {
                  'name': nameCtrl.text,
                  'type': type,
                  'category': catCtrl.text,
                  'purchase_price': double.tryParse(pPriceCtrl.text) ?? 0.0,
                  'sale_price': double.tryParse(sPriceCtrl.text) ?? 0.0,
                  'stock': double.tryParse(stockCtrl.text) ?? 0.0,
                  'min_stock': double.tryParse(minStockCtrl.text) ?? 0.0,
                };
                if (item == null) {
                  await widget.db.insert('products', data);
                } else {
                  await widget.db.update('products', data, where: 'id = ?', whereArgs: [item['id']]);
                }
                if (!mounted) return;
                Navigator.pop(ctx);
                _loadProducts();
              },
              child: const Text('ذخیره در انبار'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مدیریت انبار عطر، اسانس و ملزومات'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle, size: 28),
            onPressed: () => _openAddEditProductDialog(),
            tooltip: 'تعریف کالای جدید',
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _products.length,
        itemBuilder: (ctx, i) {
          final p = _products[i];
          final double stock = (p['stock'] as num).toDouble();
          final double minStock = (p['min_stock'] as num).toDouble();
          final bool isLowStock = stock <= minStock;
          final isGram = p['type'] == 'gram';

          return Card(
            elevation: 2,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                isLowStock ? Icons.warning_amber_rounded : Icons.check_circle,
                c
