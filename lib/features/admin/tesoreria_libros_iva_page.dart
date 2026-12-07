import 'package:flutter/material.dart';
import '../../theme/oqua_colors.dart';
import 'libro_iva_compras_page.dart';
import 'libro_iva_ventas_page.dart';

class TesoreriaLibrosIvaPage extends StatefulWidget {
  const TesoreriaLibrosIvaPage({super.key});

  @override
  State<TesoreriaLibrosIvaPage> createState() => _TesoreriaLibrosIvaPageState();
}

class _TesoreriaLibrosIvaPageState extends State<TesoreriaLibrosIvaPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Tesorería - Consolidador Fiscal & Libros IVA',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          bottom: const TabBar(
            indicatorColor: OquaColors.aqua,
            indicatorWeight: 4,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            tabs: [
              Tab(
                icon: Icon(Icons.shopping_cart_checkout_rounded),
                text: 'Libro IVA Compras (Crédito Fiscal)',
              ),
              Tab(
                icon: Icon(Icons.point_of_sale_rounded),
                text: 'Libro IVA Ventas (Débito Fiscal)',
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [LibroIvaComprasPage(), LibroIvaVentasPage()],
        ),
      ),
    );
  }
}
