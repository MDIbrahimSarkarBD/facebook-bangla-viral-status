import 'package:flutter/material.dart';
import 'item_model.dart';
import 'item_card.dart';

class ItemListScreen extends StatefulWidget {
  const ItemListScreen({super.key});

  @override
  State<ItemListScreen> createState() => _ItemListScreenState();
}

class _ItemListScreenState extends State<ItemListScreen> {
  // Dummy data for demonstration. In a real app, you'd fetch this from Firebase or an API.
  final List<ItemModel> _items = [
    ItemModel(id: 'item_001', name: 'Cool Gadget Pro'),
    ItemModel(id: 'item_002', name: 'Awesome Book Title'),
    ItemModel(id: 'item_003', name: 'Handcrafted Mug'),
    ItemModel(id: 'item_004', name: 'Smart Plant Pot'),
    ItemModel(id: 'item_005', name: 'Retro Game Console'),
    ItemModel(id: 'item_006', name: 'Ergonomic Keyboard'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Interactive Item List'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final item = _items[index];
          return ItemCard(item: item);
        },
      ),
    );
  }
}
