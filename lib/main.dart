import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PerfumeStoreApp());
}

class PerfumeStoreApp extends StatelessWidget {
  const PerfumeStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سیستم جامع مدیریت عطر و اسانس عطرینو',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.light,
        ),
      ),
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [
        Locale('fa', 'IR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      debugShowCheckedModeBanner: false,
      home: const MainDashboard(),
    );
  }
}

class MainDashboard extends StatefulWidget {
  const MainDashboard({super.key});

  @override
  State<MainDashboard> createState() => _MainDashboardState();
}

class _MainDashboardState extends State<MainDashboard> {
  int _currentIndex = 0;
  Database? _db;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initDatabase();
  }

  Future<void> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'perfume_enterprise.db');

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
          'name': 'ادکلن کرید اونتوس اصلی',
          'type': 'box',
          'category': 'ادکلن مردانه',
          'purchase_price': 6500000.0,
          'sale_price': 9800000.0,
          'stock': 10.0,
          'min_stock': 2.0
        });
        await db.insert('products', {
          'name': 'اسانس روغنی تام فورد توسکان لدر',
          'type': 'gram',
          'category': 'اسانس گرمی',
          'purchase_price': 30000.0,
          'sale_price': 55000.0,
          'stock': 500.0,
          'min_stock': 50.0
        });
        await db.insert('customers', {
          'name': 'مشتری آزاد / نقدی',
          'phone': '09130000000',
          'preferred_scent': 'تلخ و گرم',
          'points': 10
        });
      },
    );

    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _db == null) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('در حال بارگذاری پایگاه داده عطرینو...'),
            ],
          ),
        ),
      );
    }

    final screens = [
      PosScreen(db: _db!),
      InventoryScreen(db: _db!),
      CustomersScreen(db: _db!),
      InvoicesScreen(db: _db!),
    ];

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) =>
                setState(() => _currentIndex = index),
            labelType: NavigationRailLabelType.all,
            backgroundColor: const Color(0xFF1E1B4B),
            selectedIconTheme:
                const IconThemeData(color: Colors.cyanAccent, size: 28),
            unselectedIconTheme: const IconThemeData(color: Colors.white70),
            selectedLabelTextStyle: const TextStyle(
                color: Colors.cyanAccent, fontWeight: FontWeight.bold),
            unselectedLabelTextStyle: const TextStyle(color: Colors.white70),
            destinations: const [
              NavigationRailDestination(
                  icon: Icon(Icons.point_of_sale_rounded),
                  label: Text('صندوق فروش')),
              NavigationRailDestination(
                  icon: Icon(Icons.inventory_2_rounded),
                  label: Text('مدیریت انبار')),
              NavigationRailDestination(
                  icon: Icon(Icons.groups_rounded),
                  label: Text('باشگاه مشتریان')),
              NavigationRailDestination(
                  icon: Icon(Icons.receipt_long_rounded),
                  label: Text('گزارش فاکتورها')),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(child: screens[_currentIndex]),
        ],
      ),
    );
  }
}

// ==================== PDF GENERATOR UTILS ====================
class InvoicePdfService {
  static String _money(num? v) {
    final s = (v ?? 0).toStringAsFixed(0);
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      buf.write(s[i]);
      final rem = s.length - i - 1;
      if (rem > 0 && rem % 3 == 0) buf.write(',');
    }
    return buf.toString();
  }

  static Future<void> generateAndPrintPdf({
    required int invoiceId,
    required String customerName,
    required String dateTime,
    required String paymentType,
    required double totalAmount,
    required double discount,
    required double finalAmount,
    required List<Map<String, dynamic>> items,
  }) async {
    final pdf = pw.Document();

    // بارگذاری فونت استاندارد برای پشتیبانی از متون فارسی در PDF
    final font = await PdfGoogleFonts.vazirmatnRegular();
    final boldFont = await PdfGoogleFonts.vazirmatnBold();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // هدر فاکتور
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('فروشگاه تخصصی عطر و اسانس عطرینو',
                            style: pw.TextStyle(
                                font: boldFont,
                                fontSize: 18,
                                color: PdfColors.indigo900)),
                        pw.SizedBox(height: 4),
                        pw.Text('سیستم مدیریت فروش و انبارداری',
                            style: pw.TextStyle(
                                font: font,
                                fontSize: 10,
                                color: PdfColors.grey700)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('فاکتور فروش #$invoiceId',
                            style:
                                pw.TextStyle(font: boldFont, fontSize: 14)),
                        pw.SizedBox(height: 4),
                        pw.Text('تاریخ: $dateTime',
                            style: pw.TextStyle(font: font, fontSize: 10)),
                      ],
                    ),
                  ],
                ),
                pw.Divider(thickness: 2, color: PdfColors.indigo900),
                pw.SizedBox(height: 10),

                // اطلاعات مشتری
                pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey200,
                    borderRadius:
                        const pw.BorderRadius.all(pw.Radius.circular(6)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('نام مشتری: $customerName',
                          style: pw.TextStyle(font: boldFont, fontSize: 12)),
                      pw.Text('روش پرداخت: $paymentType',
                          style: pw.TextStyle(font: font, fontSize: 12)),
                    ],
                  ),
                ),
                pw.SizedBox(height: 15),

                // جدول اقلام فاکتور
                pw.Table.fromTextArray(
                  headers: [
                    'ردیف',
                    'شرح کالا / اسانس',
                    'مقدار / تعداد',
                    'قیمت واحد (تومان)',
                    'مبلغ کل (تومان)'
                  ],
                  data: List<List<String>>.generate(items.length, (index) {
                    final item = items[index];
                    return [
                      '${index + 1}',
                      '${item['product_name']}',
                      '${item['quantity']}',
                      _money(item['unit_price'] as num?),
                      _money(item['total_price'] as num?),
                    ];
                  }),
                  headerStyle: pw.TextStyle(
                      font: boldFont, fontSize: 10, color: PdfColors.white),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.indigo800),
                  cellStyle: pw.TextStyle(font: font, fontSize: 10),
                  cellAlignment: pw.Alignment.centerRight,
                ),
                pw.SizedBox(height: 20),

                // جمع کل و تخفیف
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.SizedBox(
                      width: 250,
                      child: pw.Column(
                        children: [
                          pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('جمع کل:',
                                  style: pw.TextStyle(font: font)),
                              pw.Text('${_money(totalAmount)} تومان',
                                  style: pw.TextStyle(font: font)),
                            ],
                          ),
                          pw.SizedBox(height: 5),
                          pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('تخفیف:',
                                  style: pw.TextStyle(
                                      font: font, color: PdfColors.red700)),
                              pw.Text('${_money(discount)} تومان',
                                  style: pw.TextStyle(
                                      font: font, color: PdfColors.red700)),
                            ],
                          ),
                          pw.Divider(),
                          pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('مبلغ قابل پرداخت:',
                                  style: pw.TextStyle(
                                      font: boldFont, fontSize: 12)),
                              pw.Text('${_money(finalAmount)} تومان',
                                  style: pw.TextStyle(
                                      font: boldFont,
                                      fontSize: 12,
                                      color: PdfColors.indigo900)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.Spacer(),
                pw.Divider(),
                pw.Center(
                  child: pw.Text('از حسن انتخاب شما سپاسگزاریم - عطرینو',
                      style: pw.TextStyle(
                          font: font,
                          fontSize: 10,
                          color: PdfColors.grey600)),
                ),
              ],
            ),
          );
        },
      ),
    );

    // چاپ یا نمایش پیش‌نمایش PDF
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }
}

// ==================== 1. POS SCREEN ====================
class PosScreen extends StatefulWidget {
  final Database db;
  const PosScreen({super.key, required this.db});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> customers = [];
  Map<String, dynamic>? selectedCustomer;
  final List<Map<String, dynamic>> cart = [];
  final TextEditingController discountCtrl = TextEditingController(text: '0');
  String paymentType = 'کارت‌خوان';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final pList = await widget.db.query('products');
    final cList = await widget.db.query('customers');
    if (!mounted) return;
    setState(() {
      products = pList;
      customers = cList;
      if (cList.isNotEmpty && selectedCustomer == null) {
        selectedCustomer = cList.first;
      }
    });
  }

  void _addToCart(Map<String, dynamic> product, double qty) {
    final stock = (product['stock'] as num).toDouble();
    if (qty > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('موجودی انبار کافی نیست!'), backgroundColor: Colors.red),
      );
      return;
    }

    final index = cart.indexWhere((item) => item['id'] == product['id']);
    if (index >= 0) {
      cart[index]['qty'] = (cart[index]['qty'] as double) + qty;
    } else {
      cart.add({
        'id': product['id'],
        'name': product['name'],
        'type': product['type'],
        'price': (product['sale_price'] as num).toDouble(),
        'qty': qty,
      });
    }
    setState(() {});
  }

  double get subtotal =>
      cart.fold(0.0, (sum, item) => sum + (item['price'] * item['qty']));

  double get finalAmount {
    final disc = double.tryParse(discountCtrl.text) ?? 0.0;
    return (subtotal - disc) > 0 ? (subtotal - disc) : 0.0;
  }

  Future<void> _checkout() async {
    if (cart.isEmpty) return;

    final now = DateTime.now().toString().substring(0, 19);
    final disc = double.tryParse(discountCtrl.text) ?? 0.0;
    final custName = selectedCustomer?['name'] ?? 'مشتری آزاد';

    int invId = 0;
    final List<Map<String, dynamic>> savedItems = [];

    await widget.db.transaction((txn) async {
      invId = await txn.insert('invoices', {
        'customer_name': custName,
        'total_amount': subtotal,
        'discount': disc,
        'final_amount': finalAmount,
        'payment_type': paymentType,
        'date_time': now,
      });

      for (final item in cart) {
        final itemMap = {
          'invoice_id': invId,
          'product_name': item['name'],
          'quantity': item['qty'],
          'unit_price': item['price'],
          'total_price': item['price'] * item['qty'],
        };
        await txn.insert('invoice_items', itemMap);
        savedItems.add(itemMap);

        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [item['qty'], item['id']],
        );
      }

      // افزایش امتیاز باشگاه مشتریان
      if (selectedCustomer != null) {
        await txn.rawUpdate(
          'UPDATE customers SET points = points + ? WHERE id = ?',
          [(finalAmount / 100000).floor(), selectedCustomer!['id']],
        );
      }
    });

    // تولید و چاپ PDF فاکتور بلافاصله پس از تسویه
    await InvoicePdfService.generateAndPrintPdf(
      invoiceId: invId,
      customerName: custName,
      dateTime: now,
      paymentType: paymentType,
      totalAmount: subtotal,
      discount: disc,
      finalAmount: finalAmount,
      items: savedItems,
    );

    if (!mounted) return;
    setState(() {
      cart.clear();
      discountCtrl.text = '0';
    });
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('صندوق فروش پیشرفته POS'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Text('مشتری: ',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: selectedCustomer?['id'] as int?,
                  items: customers.map((c) {
                    return DropdownMenuItem<int>(
                      value: c['id'] as int,
                      child: Text('${c['name']} (${c['points']} امتیاز)'),
                    );
                  }).toList(),
                  onChanged: (id) {
                    setState(() {
                      selectedCustomer =
                          customers.firstWhere((c) => c['id'] == id);
                    });
                  },
                ),
              ],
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
                childAspectRatio: 2.2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: products.length,
              itemBuilder: (context, index) {
                final prod = products[index];
                final isGram = prod['type'] == 'gram';
                return Card(
                  elevation: 2,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (isGram) {
                        _showGramScaleDialog(prod);
                      } else {
                        _addToCart(prod, 1.0);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(prod['name'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Text('${prod['sale_price']} تومان',
                              style: const TextStyle(
                                  color: Colors.indigo,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(
                              'موجودی: ${prod['stock']} ${isGram ? "گرم" : "عدد"}',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey.shade700)),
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
                  const Text('سبد خرید جاری',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const Divider(),
                  Expanded(
                    child: cart.isEmpty
                        ? const Center(
                            child: Text('سبد خرید خالی است',
                                style: TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            itemCount: cart.length,
                            itemBuilder: (context, index) {
                              final item = cart[index];
                              return ListTile(
                                dense: true,
                                title: Text(item['name'],
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    'تعداد: ${item['qty']} | قیمت: ${item['price']}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red, size: 20),
                                  onPressed: () =>
                                      setState(() => cart.removeAt(index)),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('جمع اقلام:'),
                        Text('${subtotal.toStringAsFixed(0)} تومان'),
                      ]),
                  const SizedBox(height: 8),
                  TextField(
                    controller: discountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'تخفیف دستی (تومان)',
                        border: OutlineInputBorder(),
                        isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: paymentType,
                    decoration: const InputDecoration(
                        labelText: 'روش پرداخت',
                        border: OutlineInputBorder(),
                        isDense: true),
                    items: ['کارت‌خوان', 'نقدی', 'نسیه / حساب مشتری']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (val) => setState(() => paymentType = val!),
                  ),
                  const SizedBox(height: 12),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('مبلغ قابل پرداخت:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('${finalAmount.toStringAsFixed(0)} تومان',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.indigo)),
                      ]),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12)),
                    onPressed: _checkout,
                    icon: const Icon(Icons.print),
                    label: const Text('تسویه و چاپ PDF فاکتور',
                        style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showGramScaleDialog(Map<String, dynamic> product) {
    final weightCtrl = TextEditingController(text: '15');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('وزن‌کشی اسانس: ${product['name']}'),
        content: TextField(
          controller: weightCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'مقدار به گرم', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
            onPressed: () {
              final w = double.tryParse(weightCtrl.text);
              if (w != null && w > 0) {
                Navigator.pop(ctx);
                _addToCart(product, w);
              }
            },
            child: const Text('افزودن به سبد'),
          ),
        ],
      ),
    );
  }
}

// ==================== 2. INVENTORY SCREEN ====================
class InventoryScreen extends StatefulWidget {
  final Database db;
  const InventoryScreen({super.key, required this.db});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Map<String, dynamic>> products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final res = await widget.db.query('products', orderBy: 'id DESC');
    if (!mounted) return;
    setState(() => products = res);
  }

  void _showProductForm({Map<String, dynamic>? item}) {
    final nameCtrl = TextEditingController(text: item?['name'] ?? '');
    String type = item?['type'] ?? 'box';
    final catCtrl = TextEditingController(text: item?['category'] ?? 'ادکلن');
    final purchaseCtrl = TextEditingController(
        text: item != null ? item['purchase_price'].toString() : '1000000');
    final saleCtrl = TextEditingController(
        text: item != null ? item['sale_price'].toString() : '1500000');
    final stockCtrl = TextEditingController(
        text: item != null ? item['stock'].toString() : '10');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'افزودن کالای جدید' : 'ویرایش کالا'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'نام کالا')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'نوع واحد'),
                items: const [
                  DropdownMenuItem(
                      value: 'box', child: Text('عدد / جعبه (ادکلن)')),
                  DropdownMenuItem(
                      value: 'gram', child: Text('گرم (اسانس روغنی)')),
                ],
                onChanged: (v) => type = v!,
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(labelText: 'دسته‌بندی')),
              const SizedBox(height: 8),
              TextField(
                  controller: purchaseCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'قیمت خرید (تومان)')),
              const SizedBox(height: 8),
              TextField(
                  controller: saleCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'قیمت فروش (تومان)')),
              const SizedBox(height: 8),
              TextField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'موجودی انبار')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final data = {
                'name': nameCtrl.text,
                'type': type,
                'category': catCtrl.text,
                'purchase_price': double.tryParse(purchaseCtrl.text) ?? 0.0,
                'sale_price': double.tryParse(saleCtrl.text) ?? 0.0,
                'stock': double.tryParse(stockCtrl.text) ?? 0.0,
                'min_stock': 5.0,
              };

              if (item == null) {
                await widget.db.insert('products', data);
              } else {
                await widget.db.update('products', data,
                    where: 'id = ?', whereArgs: [item['id']]);
              }

              if (!mounted) return;
              Navigator.pop(ctx);
              _loadProducts();
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مدیریت انبار دوگانه'),
        actions: [
          FilledButton.icon(
            onPressed: () => _showProductForm(),
            icon: const Icon(Icons.add),
            label: const Text('افزودن کالا'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final prod = products[index];
          final isGram = prod['type'] == 'gram';
          return Card(
            child: ListTile(
              title: Text(prod['name'],
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  'خرید: ${prod['purchase_price']} | فروش: ${prod['sale_price']}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Chip(
                      label: Text(
                          'موجودی: ${prod['stock']} ${isGram ? "گرم" : "عدد"}')),
                  IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      onPressed: () => _showProductForm(item: prod)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ==================== 3. CUSTOMERS SCREEN (CRM) ====================
class CustomersScreen extends StatefulWidget {
  final Database db;
  const CustomersScreen({super.key, required this.db});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> customers = [];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    final res = await widget.db.query('customers', orderBy: 'points DESC');
    if (!mounted) return;
    setState(() => customers = res);
  }

  void _showCustomerForm({Map<String, dynamic>? item}) {
    final nameCtrl = TextEditingController(text: item?['name'] ?? '');
    final phoneCtrl = TextEditingController(text: item?['phone'] ?? '');
    final scentCtrl =
        TextEditingController(text: item?['preferred_scent'] ?? '');
    final pointsCtrl = TextEditingController(
        text: item != null ? item['points'].toString() : '0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'افزودن مشتری جدید' : 'ویرایش مشتری'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'نام مشتری')),
              const SizedBox(height: 8),
              TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'شماره تماس')),
              const SizedBox(height: 8),
              TextField(
                  controller: scentCtrl,
                  decoration:
                      const InputDecoration(labelText: 'رایحه مورد علاقه')),
              const SizedBox(height: 8),
              TextField(
                  controller: pointsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'امتیاز باشگاه')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final data = {
                'name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'preferred_scent': scentCtrl.text.trim(),
                'points': int.tryParse(pointsCtrl.text) ?? 0,
              };
              if (data['name']!.isEmpty) return;

              try {
                if (item == null) {
                  await widget.db.insert('customers', data);
                } else {
                  await widget.db.update('customers', data,
                      where: 'id = ?', whereArgs: [item['id']]);
                }
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                      content: Text('این شماره تماس قبلاً ثبت شده است!'),
                      backgroundColor: Colors.red),
                );
                return;
              }

              if (!mounted) return;
              Navigator.pop(ctx);
              _loadCustomers();
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCustomer(Map<String, dynamic> item) async {
    await widget.db.delete('customers',
        where: 'id = ?', whereArgs: [item['id']]);
    _loadCustomers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('باشگاه مشتریان و CRM'),
        actions: [
          FilledButton.icon(
            onPressed: () => _showCustomerForm(),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('مشتری جدید'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: customers.isEmpty
          ? const Center(child: Text('هنوز مشتری‌ای ثبت نشده است'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: customers.length,
              itemBuilder: (context, index) {
                final c = customers[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.indigo.shade100,
                      child: Text(
                        '${c['points']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.indigo),
                      ),
                    ),
                    title: Text(c['name'],
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        'تلفن: ${c['phone']} | رایحه: ${c['preferred_scent'] ?? '-'}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                            icon: const Icon(Icons.edit, color: Colors.blue),
                            onPressed: () => _showCustomerForm(item: c)),
                        IconButton(
                            icon:
                                const Icon(Icons.delete, color: Colors.redAccent),
                            onPressed: () => _deleteCustomer(c)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// ==================== 4. INVOICES SCREEN ====================
class InvoicesScreen extends StatefulWidget {
  final Database db;
  const InvoicesScreen({super.key, required this.db});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Map<String, dynamic>> invoices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    final res = await widget.db.query('invoices', orderBy: 'id DESC');
    if (!mounted) return;
    setState(() {
      invoices = res;
      _loading = false;
    });
  }

  Future<void> _reprint(Map<String, dynamic> inv) async {
    final items = await widget.db.query('invoice_items',
        where: 'invoice_id = ?', whereArgs: [inv['id']]);
    await InvoicePdfService.generateAndPrintPdf(
      invoiceId: inv['id'] as int,
      customerName: '${inv['customer_name']}',
      dateTime: '${inv['date_time']}',
      paymentType: '${inv['payment_type']}',
      totalAmount: (inv['total_amount'] as num).toDouble(),
      discount: (inv['discount'] as num).toDouble(),
      finalAmount: (inv['final_amount'] as num).toDouble(),
      items: items,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    double totalSales = 0;
    for (final inv in invoices) {
      totalSales += (inv['final_amount'] as num).toDouble();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('گزارش فاکتورها'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              child: Text(
                'تعداد: ${invoices.length} | جمع فروش: ${totalSales.toStringAsFixed(0)} تومان',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
      body: invoices.isEmpty
          ? const Center(child: Text('هنوز فاکتوری صادر نشده است'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: invoices.length,
              itemBuilder: (context, index) {
                final inv = invoices[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.receipt_long,
                        color: Colors.indigo),
                    title: Text(
                        'فاکتور #${inv['id']} - ${inv['customer_name']}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        '${inv['date_time']} | ${inv['payment_type']} | تخفیف: ${inv['discount']}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(inv['final_amount'] as num).toStringAsFixed(0)} تومان',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.indigo),
                        ),
                        IconButton(
                          icon: const Icon(Icons.print, color: Colors.blue),
                          tooltip: 'چاپ مجدد فاکتور',
                          onPressed: () => _reprint(inv),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
