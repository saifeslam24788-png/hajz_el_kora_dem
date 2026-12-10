import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'dart:io';

const clubName = 'نادي الأمل';
const pitches = ['الملعب الأول', 'الملعب الثاني', 'الملعب الثالث'];
// بعد إعداد Firebase، ضع UID حساب المدير هنا في Firestore:
// users/{uid} => { role: "admin", name: "مدير النادي" }

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(); // أضف ملف firebase_options.dart عبر FlutterFire CLI
  runApp(const AlAmalApp());
}

class AlAmalApp extends StatelessWidget {
  const AlAmalApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: clubName,
    theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true, fontFamily: 'Arial'),
    home: const AuthGate(),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snap.data == null) return const LoginPage();
      return const HomePage();
    },
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool create = false, busy = false;
  String error = '';
  Future<void> submit() async {
    setState(() { busy = true; error = ''; });
    try {
      UserCredential cred;
      if (create) {
        cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email.text.trim(), password: password.text);
        await FirebaseFirestore.instance.collection('users').doc(cred.user!.uid)
          .set({'role':'customer','createdAt':FieldValue.serverTimestamp()});
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email.text.trim(), password: password.text);
      }
    } on FirebaseAuthException catch (e) { setState(() => error = e.message ?? 'تعذر تسجيل الدخول'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(clubName)),
    body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(
      children: [
        const Icon(Icons.sports_soccer, size: 72, color: Colors.green),
        const Text('حجز ملاعب كرة القدم', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        TextField(controller: email, decoration: const InputDecoration(labelText:'البريد الإلكتروني', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText:true, decoration: const InputDecoration(labelText:'كلمة المرور', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.red)),
        FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'جارٍ التنفيذ...' : create ? 'إنشاء حساب' : 'دخول')),
        TextButton(onPressed: () => setState(() => create = !create),
          child: Text(create ? 'لديك حساب؟ تسجيل الدخول' : 'مستخدم جديد؟ إنشاء حساب')),
      ],
    ))),
  );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  Future<bool> isAdmin() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    return doc.data()?['role'] == 'admin';
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: isAdmin(),
    builder: (context, snap) {
      final admin = snap.data == true;
      return Scaffold(
        appBar: AppBar(title: const Text('نادي الأمل'), actions: [
          IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout))
        ]),
        body: snap.connectionState != ConnectionState.done
          ? const Center(child:CircularProgressIndicator())
          : admin ? const AdminPage() : const CustomerPage(),
      );
    },
  );
}

class CustomerPage extends StatelessWidget {
  const CustomerPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('احجز ملعبك', style: TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    ...pitches.map((p) => Card(child: ListTile(
      leading: const Icon(Icons.sports_soccer, color:Colors.green),
      title: Text(p), subtitle: const Text('اختر اليوم والموعد المناسب'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingPage(pitch:p))),
    ))),
    const SizedBox(height:16),
    const Text('حجوزاتي', style: TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
      stream: FirebaseFirestore.instance.collection('bookings')
        .where('customerId', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
        .orderBy('createdAt', descending:true).snapshots(),
      builder: (context,s) {
        if (!s.hasData) return const Center(child:CircularProgressIndicator());
        if (s.data!.docs.isEmpty) return const Text('لا توجد حجوزات حتى الآن');
        return Column(children:s.data!.docs.map((d) {
          final b=d.data();
          return Card(child: ListTile(title:Text('${b['pitch']} - ${b['date']}'),
            subtitle:Text('${b['time']} | ${b['status']} | الدفع: ${b['paymentStatus']}')));
        }).toList());
      },
    )
  ]);
}

class BookingPage extends StatefulWidget {
  final String pitch;
  const BookingPage({super.key, required this.pitch});
  @override
  State<BookingPage> createState()=>_BookingPageState();
}
class _BookingPageState extends State<BookingPage> {
  DateTime date=DateTime.now().add(const Duration(days:1));
  String time='18:00';
  final phone=TextEditingController(), note=TextEditingController();
  bool busy=false;
  final times=['16:00','17:00','18:00','19:00','20:00','21:00','22:00'];
  Future<void> book() async {
    setState(()=>busy=true);
    try {
      final dateKey=DateFormat('yyyy-MM-dd').format(date);
      final ref=FirebaseFirestore.instance.collection('bookings');
      final existing=await ref.where('pitch',isEqualTo:widget.pitch)
        .where('date',isEqualTo:dateKey).where('time',isEqualTo:time)
        .where('status',whereIn:['pending','confirmed']).get();
      if(existing.docs.isNotEmpty) {
        if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('هذا الموعد محجوز بالفعل')));
        return;
      }
      await ref.add({
        'customerId':FirebaseAuth.instance.currentUser!.uid,
        'pitch':widget.pitch,'date':dateKey,'time':time,'phone':phone.text.trim(),
        'note':note.text.trim(),'status':'pending','paymentStatus':'awaiting_proof',
        'paymentMethod':'instapay_manual','proofUrl':null,
        'createdAt':FieldValue.serverTimestamp(),
      });
      if(mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم إرسال طلب الحجز. ارفع إثبات التحويل من صفحة الإدارة أو تواصل مع النادي.'))); Navigator.pop(context); }
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('حدث خطأ: $e')));
    } finally { if(mounted) setState(()=>busy=false); }
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('حجز ${widget.pitch}')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      ListTile(title:const Text('تاريخ الحجز'),subtitle:Text(DateFormat('yyyy-MM-dd').format(date)),
        trailing:const Icon(Icons.calendar_month),onTap:()async{
          final d=await showDatePicker(context:context,initialDate:date,firstDate:DateTime.now(),lastDate:DateTime.now().add(const Duration(days:90)));
          if(d!=null)setState(()=>date=d);
        }),
      const Text('اختر الموعد'),
      Wrap(spacing:8,children:times.map((t)=>ChoiceChip(label:Text(t),selected:time==t,onSelected:(_)=>setState(()=>time=t))).toList()),
      const SizedBox(height:16),
      TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'رقم الهاتف',border:OutlineInputBorder())),
      const SizedBox(height:12),
      TextField(controller:note,decoration:const InputDecoration(labelText:'ملاحظات (اختياري)',border:OutlineInputBorder())),
      const SizedBox(height:16),
      const Card(child:Padding(padding:EdgeInsets.all(12),child:Text('الدفع: تحويل يدوي عبر InstaPay. سيظل الحجز قيد المراجعة حتى يراجع الأدمن إثبات التحويل ويؤكد الدفع.'))),
      FilledButton(onPressed:busy?null:book,child:Text(busy?'جارٍ إرسال الطلب...':'إرسال طلب الحجز')),
    ]),
  );
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});
  @override
  Widget build(BuildContext context)=>Column(children:[
    const Padding(padding:EdgeInsets.all(16),child:Text('لوحة تحكم مدير نادي الأمل',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold))),
    Expanded(child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
      stream:FirebaseFirestore.instance.collection('bookings').orderBy('createdAt',descending:true).snapshots(),
      builder:(context,s){
        if(!s.hasData)return const Center(child:CircularProgressIndicator());
        if(s.data!.docs.isEmpty)return const Center(child:Text('لا توجد حجوزات'));
        return ListView(children:s.data!.docs.map((d){
          final b=d.data();
          return AdminBookingCard(id:d.id,data:b);
        }).toList());
      },
    ))
  ]);
}

class AdminBookingCard extends StatelessWidget {
  final String id; final Map<String,dynamic> data;
  const AdminBookingCard({super.key,required this.id,required this.data});
  Future<void> update(String status,String payment) async {
    await FirebaseFirestore.instance.collection('bookings').doc(id).update({'status':status,'paymentStatus':payment,'reviewedAt':FieldValue.serverTimestamp(),'reviewedBy':FirebaseAuth.instance.currentUser!.uid});
  }
  Future<void> uploadProof(BuildContext context) async {
    final image=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:75);
    if(image==null)return;
    final ref=FirebaseStorage.instance.ref('payment_proofs/$id-${DateTime.now().millisecondsSinceEpoch}.jpg');
    await ref.putFile(File(image.path));
    final url=await ref.getDownloadURL();
    await FirebaseFirestore.instance.collection('bookings').doc(id).update({'proofUrl':url,'paymentStatus':'proof_submitted'});
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم رفع الإثبات')));
  }
  @override
  Widget build(BuildContext context)=>Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:6),child:Padding(
    padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('${data['pitch']} | ${data['date']} | ${data['time']}',style:const TextStyle(fontWeight:FontWeight.bold)),
      Text('العميل: ${data['customerId']}'),
      Text('الهاتف: ${data['phone']??'-'}'),
      Text('الحالة: ${data['status']} | الدفع: ${data['paymentStatus']}'),
      if(data['proofUrl']!=null)TextButton(onPressed:()=>showDialog(context:context,builder:(_)=>AlertDialog(content:Image.network(data['proofUrl']))),child:const Text('عرض إثبات التحويل')),
      Wrap(spacing:8,children:[
        OutlinedButton(onPressed:()=>uploadProof(context),child:const Text('رفع إثبات')),
        FilledButton(onPressed:()=>update('confirmed','paid'),child:const Text('تأكيد الحجز والدفع')),
        TextButton(onPressed:()=>update('rejected','rejected'),child:const Text('رفض')),
      ])
    ]),
  ));
}
