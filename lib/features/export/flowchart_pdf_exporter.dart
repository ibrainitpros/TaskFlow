import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart' show Offset;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/models/models.dart';
import '../flowchart/flowchart_layout.dart';

class FlowchartPdfExporter {
  const FlowchartPdfExporter();

  Future<Uint8List> build({
    required String title,
    required List<Task> tasks,
    required List<Project> projects,
    required List<TaskDependency> dependencies,
  }) async {
    final positions = FlowchartLayout.positionsFor(
      tasks: tasks,
      projects: projects,
    );

    var maxX = 420.0;
    var maxY = 420.0;
    for (final offset in positions.values) {
      maxX = math.max(maxX, offset.dx + FlowchartLayout.nodeWidth + 48);
      maxY = math.max(maxY, offset.dy + FlowchartLayout.nodeHeight + 48);
    }

    final visible = tasks.map((t) => t.id).toSet();
    final edges = dependencies
        .where(
          (d) =>
              visible.contains(d.fromTaskId) &&
              visible.contains(d.toTaskId) &&
              positions.containsKey(d.fromTaskId) &&
              positions.containsKey(d.toTaskId),
        )
        .toList();

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          math.max(maxX + 64, 620),
          math.max(maxY + 120, 720),
          marginAll: 24,
        ),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                '${tasks.length} tasks · ${edges.length} links · TaskFlow',
                style: const pw.TextStyle(
                  fontSize: 11,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 16),
              pw.SizedBox(
                width: maxX,
                height: maxY,
                child: pw.Stack(
                  children: [
                    pw.Positioned.fill(
                      child: pw.CustomPaint(
                        size: PdfPoint(maxX, maxY),
                        painter: (canvas, size) {
                          canvas
                            ..setStrokeColor(PdfColors.blue400)
                            ..setLineWidth(1.4);
                          for (final dep in edges) {
                            final from = positions[dep.fromTaskId]!;
                            final to = positions[dep.toTaskId]!;
                            final start = Offset(
                              from.dx + FlowchartLayout.nodeWidth / 2,
                              from.dy + FlowchartLayout.nodeHeight,
                            );
                            final end = Offset(
                              to.dx + FlowchartLayout.nodeWidth / 2,
                              to.dy,
                            );
                            canvas.drawLine(start.dx, start.dy, end.dx, end.dy);
                          }
                          canvas.strokePath();
                        },
                      ),
                    ),
                    for (final task in tasks)
                      if (positions[task.id] != null)
                        pw.Positioned(
                          left: positions[task.id]!.dx,
                          top: positions[task.id]!.dy,
                          child: _node(task),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
    return doc.save();
  }

  pw.Widget _node(Task task) {
    return pw.Container(
      width: FlowchartLayout.nodeWidth,
      height: FlowchartLayout.nodeHeight,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: PdfColors.grey500),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        children: [
          pw.Container(
            width: 10,
            height: 10,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600),
              borderRadius: pw.BorderRadius.circular(2),
              color: task.isCompleted ? PdfColors.blue600 : PdfColors.white,
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Text(
              task.title,
              maxLines: 2,
              style: pw.TextStyle(
                fontSize: 10,
                color: task.isCompleted ? PdfColors.grey600 : PdfColors.black,
                decoration: task.isCompleted
                    ? pw.TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
