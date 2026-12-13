import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await StoreDb.instance.init();
  runApp(const PerfumeApp());
}

class Product {
  final int id; final String name; final String brand; final int price; final int stock;
  const Product({required this.id, required this.name, required this.brand, required this.price, required this.stock});
  factory Product.fromMap(Map<String, Object?> m) => Product(id:m['id'] as int, name:m['name'] as String, brand:m['brand'] as String, price:m['price'] as int, stock:m['stock'] as int);
}

class StoreDb {
  StoreDb._(); static final instance = StoreDb._(); late Database db;
  Future<void> init() async {
    final path = p.join(await getDatabasesPath(), 'perfume_pos.db');
    db = await openDatabase(path, version:1, onCreate:(d, _) async {
      await d.execute('CREATE TABLE products(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, brand TEXT NOT NULL, price INTEGER NOT NULL, stock INTEGER NOT NULL)');
      await d.execute('CREATE TABLE sales(id INTEGER PRIMARY KEY AUTOINCREMENT, total INTEGER NOT NULL, created_at TEXT NOT NULL)');
      final batch = d.batch();
      for (final x in [
        ['بلو شنل', 'Chanel', 8500000, 12], ['ساواج', 'Dior', 7200000, 9], ['باکارات رژ', 'Maison Francis Kurkdjian', 12800000, 5], ['بلک اوپیوم', 'Yves Saint Laurent', 6900000, 8], ['لایت بلو', 'Dolce & Gabbana', 5800000, 10], ['عود وود', 'Tom Ford', 14900000, 4],
      ]) { batch.insert('products', {'name':x[0], 'brand':x[1], 'price':x[2], 'stock':x[3]}); }
      await batch.commit(noResult:true);
    });
  }
  Future<List<Product>> products() async => (await db.query('products', orderBy:'name')).map(Product.fromMap).toList();
  Future<void> checkout(Map<int,int> cart, int total) async {
    await db.transaction((txn) async {
      for (final e in cart.entries) {
        final rows = await txn.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ? AND stock >= ?', [e.value,e.key,e.value]);
        if (rows != 1) throw Exception('موجودی یکی از کالاها کافی نیست');
      }
      await txn.insert('sales', {'total':total,'created_at':DateTime.now().toIso8601String()});
    });
  }
}

class PerfumeApp extends StatelessWidget {
  const PerfumeApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(title:'عطرینو | فروش و انبار', debugShowCheckedModeBanner:false, theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff7652a8)),useMaterial3:true), home:const PosPage());
}

class PosPage extends StatefulWidget { const PosPage({super.key}); @override State<PosPage> createState()=>_PosPageState(); }
class _PosPageState extends State<PosPage> {
  List<Product> items=[]; final Map<int,int> cart={}; bool loading=true;
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async { final x=await StoreDb.instance.products(); if(mounted)setState(() { items=x; loading=false; }); }
  int get total => items.fold(0,(s,x)=>s+x.price*(cart[x.id]??0));
  void add(Product x) { if((cart[x.id]??0)>=x.stock){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('موجودی این کالا کافی نیست')));return;} setState(()=>cart[x.id]=(cart[x.id]??0)+1); }
  String money(int n)=>'${n.toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'),(_)=>',')} تومان';
  Future<void> pay() async { if(cart.isEmpty)return; try { await StoreDb.instance.checkout(cart,total); setState(cart.clear); await refresh(); if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('فروش ثبت شد و موجودی به‌روز شد'))); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString()))); await refresh(); } }
  @override Widget build(BuildContext context) => Directionality(textDirection:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:const Text('عطرینو | فروشگاه عطر'),centerTitle:true,actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'به‌روزرسانی')]),body:loading?const Center(child:CircularProgressIndicator()):LayoutBuilder(builder:(context,c)=>Row(children:[Expanded(flex:3,child:Column(children:[Padding(padding:const EdgeInsets.all(16),child:Row(children:[Text('موجودی انبار',style:Theme.of(context).textTheme.titleLarge),const Spacer(),Text('${items.length} محصول') ])),Expanded(child:GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:c.maxWidth>850?3:2,childAspectRatio:0.83,crossAxisSpacing:12,mainAxisSpacing:12),itemCount:items.length,itemBuilder:(context,i){final x=items[i];return Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:()=>add(x),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Icon(Icons.spa_outlined,size:32,color:Color(0xff7652a8)),const Spacer(),Text(x.name,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),Text(x.brand, maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Colors.grey[600])),const SizedBox(height:8),Text(money(x.price),style:const TextStyle(fontWeight:FontWeight.w600)),const SizedBox(height:5),Row(children:[Text('موجودی: ${x.stock}'),const Spacer(),Icon(Icons.add_circle,color:x.stock>0?const Color(0xff7652a8):Colors.grey)])]))));}))) ])),Expanded(flex:2,child:Container(color:Theme.of(context).colorScheme.surfaceContainer,child:Column(children:[Padding(padding:const EdgeInsets.all(16),child:Text('سبد خرید',style:Theme.of(context).textTheme.titleLarge)),Expanded(child:cart.isEmpty?const Center(child:Text('هنوز کالایی انتخاب نشده')):ListView(children:items.where((x)=>(cart[x.id]??0)>0).map((x)=>ListTile(title:Text(x.name),subtitle:Text(money(x.price)),trailing:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(onPressed:()=>setState(()=>cart[x.id]=cart[x.id]!-1),icon:const Icon(Icons.remove_circle_outline)),Text('${cart[x.id]}'),IconButton(onPressed:()=>add(x),icon:const Icon(Icons.add_circle_outline))]))).toList())),const Divider(),Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[const Text('جمع کل',style:TextStyle(fontWeight:FontWeight.bold)),const Spacer(),Text(money(total),style:const TextStyle(fontWeight:FontWeight.bold))])),Padding(padding:const EdgeInsets.all(16),child:SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:cart.isEmpty?null:pay,icon:const Icon(Icons.point_of_sale),label:const Padding(padding:EdgeInsets.all(12),child:Text('ثبت فروش')))))]))))])));
}
