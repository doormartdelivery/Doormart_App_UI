import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/order_model.dart';
import 'invoice_file_saver.dart';

const _kGreen = PdfColor.fromInt(0xFF0B6B3A);
const _kGreenDark = PdfColor.fromInt(0xFF0A5530);
const _kOrange = PdfColor.fromInt(0xFFF26B1D);
const _kLime = PdfColor.fromInt(0xFF8CC63F);
const _kSoft = PdfColor.fromInt(0xFFE9F6EC);
const _kSoftRow = PdfColor.fromInt(0xFFEEF8EF);
const _kLine = PdfColor.fromInt(0xFF7FBF95);

/// Creates and saves a customer invoice PDF matching the DoorMart website invoice.
Future<String?> downloadCustomerInvoice(OrderModel order) async {
  final invoiceNumber = order.invoiceNumber?.trim();
  if (invoiceNumber == null || invoiceNumber.isEmpty) {
    throw StateError(
      'Bill number is not available until delivery is completed',
    );
  }

  pw.MemoryImage? logoImage;
  try {
    final logoBytes = await rootBundle.load('assets/images/doormartLogo.jpeg');
    logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
  } catch (_) {}

  final document = pw.Document();
  final subtotal = order.products.asMap().entries.fold<double>(
    0,
    (sum, entry) =>
        sum +
        entry.value.price *
            (entry.key < order.quantities.length
                ? order.quantities[entry.key]
                : 1),
  );

  final tableRows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: _kGreenDark),
      children: [
        _headerCell('S.No', align: pw.TextAlign.center),
        _headerCell('Item Description', align: pw.TextAlign.left),
        _headerCell('Qty', align: pw.TextAlign.center),
        _headerCell('Amount (Rs.)', align: pw.TextAlign.center),
      ],
    ),
  ];

  if (order.products.isEmpty) {
    tableRows.add(
      pw.TableRow(
        children: [
          _bodyCell('1', align: pw.TextAlign.center),
          _bodyCell('No item details available'),
          _bodyCell('-', align: pw.TextAlign.center),
          _bodyCell(_money(0), align: pw.TextAlign.center),
        ],
      ),
    );
  } else {
    for (var index = 0; index < order.products.length; index++) {
      final product = order.products[index];
      final quantity = index < order.quantities.length
          ? order.quantities[index]
          : 1;
      final amount = product.price * quantity;
      final split = _splitName(product.name);
      final qtyLabel = [
        '$quantity',
        if (product.unit.trim().isNotEmpty) product.unit.trim(),
      ].join(' · ');

      tableRows.add(
        pw.TableRow(
          children: [
            _bodyCell('${index + 1}', align: pw.TextAlign.center, bold: true),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    split.main,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: _kGreenDark,
                    ),
                  ),
                  if (split.sub.isNotEmpty)
                    pw.Text(
                      split.sub,
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: _kGreenDark,
                      ),
                    ),
                ],
              ),
            ),
            _bodyCell(qtyLabel, align: pw.TextAlign.center, bold: true),
            _bodyCell(_money(amount), align: pw.TextAlign.center, bold: true),
          ],
        ),
      );
    }
  }

  tableRows.add(_summaryTableRow('Items Subtotal', subtotal));
  tableRows.add(_summaryTableRow('Delivery Fee', order.deliveryFee));
  if (order.gstAmount > 0) {
    tableRows.add(_summaryTableRow('GST', order.gstAmount));
  }

  // Final TOTAL row matching the website's dark-green highlight cell.
  tableRows.add(
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: _kSoftRow),
      children: [
        pw.SizedBox(),
        pw.SizedBox(),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TOTAL',
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: _kGreenDark,
              ),
            ),
          ),
        ),
        pw.Container(
          color: _kGreenDark,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          alignment: pw.Alignment.center,
          child: pw.Text(
            _money(order.total),
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
      ],
    ),
  );

  final displayName = order.customerName.trim().isEmpty
      ? 'Customer'
      : order.customerName.trim();

  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(24, 22, 24, 18),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // Header: Logo/Brand + Tagline
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (logoImage != null) ...[
                    pw.ClipRRect(
                      horizontalRadius: 10,
                      verticalRadius: 10,
                      child: pw.Image(
                        logoImage,
                        width: 58,
                        height: 58,
                        fit: pw.BoxFit.cover,
                      ),
                    ),
                    pw.SizedBox(width: 10),
                  ],
                  pw.RichText(
                    text: pw.TextSpan(
                      children: [
                        pw.TextSpan(
                          text: 'Door',
                          style: pw.TextStyle(
                            fontSize: 28,
                            fontWeight: pw.FontWeight.bold,
                            color: _kGreen,
                          ),
                        ),
                        pw.TextSpan(
                          text: 'Mart',
                          style: pw.TextStyle(
                            fontSize: 28,
                            fontWeight: pw.FontWeight.bold,
                            color: _kOrange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Your Local Store,',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      fontStyle: pw.FontStyle.italic,
                      color: _kGreenDark,
                    ),
                  ),
                  pw.Text(
                    'Delivered to Your Door',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      fontStyle: pw.FontStyle.italic,
                      color: _kGreenDark,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    width: 130,
                    height: 2.5,
                    decoration: pw.BoxDecoration(
                      color: _kOrange,
                      borderRadius: pw.BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // Bill No. + Date row
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Container(
                decoration: pw.BoxDecoration(
                  color: _kSoft,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: pw.BoxDecoration(
                        color: _kGreen,
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Text(
                        'Bill No.',
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: pw.Text(
                        invoiceNumber,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: _kGreenDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              pw.Row(
                children: [
                  pw.Text(
                    'Date',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: _kGreenDark,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _kSoft,
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Text(
                      _date(order.createdAt),
                      style: pw.TextStyle(
                        fontSize: 11.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _kGreenDark,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Divider(color: _kGreen, thickness: 1.2),
          pw.SizedBox(height: 8),

          // Customer Name & details
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'Customer Name :  ',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: _kGreenDark,
                ),
              ),
              pw.Text(
                displayName,
                style: pw.TextStyle(
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _kGreenDark,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Container(height: 1, color: _kGreenDark),
              ),
            ],
          ),
          if (order.customerPhone.isNotEmpty || order.address.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              [
                if (order.customerPhone.isNotEmpty)
                  'Phone: ${order.customerPhone}',
                if (order.address.isNotEmpty) order.address,
              ].join('  |  '),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 14),

          // Rounded Item & Summary Table
          pw.Container(
            decoration: pw.BoxDecoration(
              borderRadius: pw.BorderRadius.circular(10),
              border: pw.Border.all(color: _kGreenDark, width: 1.5),
            ),
            child: pw.ClipRRect(
              horizontalRadius: 10,
              verticalRadius: 10,
              child: pw.Table(
                border: pw.TableBorder(
                  horizontalInside: const pw.BorderSide(
                    color: _kLine,
                    width: 0.8,
                  ),
                  verticalInside: const pw.BorderSide(
                    color: _kLine,
                    width: 0.8,
                  ),
                ),
                columnWidths: const {
                  0: pw.FixedColumnWidth(46),
                  1: pw.FlexColumnWidth(4),
                  2: pw.FixedColumnWidth(88),
                  3: pw.FixedColumnWidth(104),
                },
                children: tableRows,
              ),
            ),
          ),

          pw.Spacer(),

          // Footer: Thank you + Feature badges
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Thank you',
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        fontStyle: pw.FontStyle.italic,
                        color: _kGreenDark,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Container(
                      width: 110,
                      height: 2,
                      color: _kOrange,
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'for shopping with Door Mart!',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        fontStyle: pw.FontStyle.italic,
                        color: _kGreenDark,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Container(
                width: 1.2,
                height: 68,
                color: _kGreenDark,
                margin: const pw.EdgeInsets.symmetric(horizontal: 14),
              ),
              pw.Expanded(
                flex: 5,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _featureLine('Quality Products'),
                    _featureLine('Safe & Secure Shopping'),
                    _featureLine('Fast & Reliable Delivery'),
                    _featureLine('Your Satisfaction Our Priority'),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // Bottom Banner
          pw.Container(
            decoration: const pw.BoxDecoration(
              color: _kGreenDark,
              border: pw.Border(
                top: pw.BorderSide(color: _kOrange, width: 3.5),
              ),
            ),
            padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            child: pw.Center(
              child: pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(
                      text: 'Door Mart',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    const pw.TextSpan(
                      text: '   |   Everything You Need, Delivered.',
                      style: pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  final bytes = await document.save();
  final filename = 'doormart-invoice-$invoiceNumber.pdf';
  return saveInvoiceBytes(Uint8List.fromList(bytes), filename);
}

pw.Widget _headerCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 10.5,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
    ),
  );
}

pw.Widget _bodyCell(
  String text, {
  pw.TextAlign align = pw.TextAlign.left,
  bool bold = false,
}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 10,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: _kGreenDark,
      ),
    ),
  );
}

pw.TableRow _summaryTableRow(String label, double value) {
  return pw.TableRow(
    decoration: const pw.BoxDecoration(color: _kSoftRow),
    children: [
      pw.SizedBox(),
      pw.SizedBox(),
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _kGreenDark,
            ),
          ),
        ),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: pw.Center(
          child: pw.Text(
            _money(value),
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _kGreenDark,
            ),
          ),
        ),
      ),
    ],
  );
}

pw.Widget _featureLine(String label) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
    child: pw.Row(
      children: [
        pw.Container(
          width: 6,
          height: 6,
          decoration: const pw.BoxDecoration(
            color: _kLime,
            shape: pw.BoxShape.circle,
          ),
        ),
        pw.SizedBox(width: 7),
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 9.5, color: _kGreenDark),
        ),
      ],
    ),
  );
}

({String main, String sub}) _splitName(String name) {
  final match = RegExp(r'^(.*?)\s*(\([^)]*\))\s*$').firstMatch(name.trim());
  if (match != null && (match.group(1) ?? '').isNotEmpty) {
    return (main: match.group(1)!, sub: match.group(2) ?? '');
  }
  return (main: name.trim(), sub: '');
}

String _money(double value) => 'Rs. ${value.toStringAsFixed(2)}';

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
