import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For Clipboard
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'item_model.dart';

class ItemCard extends StatefulWidget {
  final ItemModel item;

  const ItemCard({super.key, required this.item});

  @override
  State<ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<ItemCard> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? _currentUser;

  // Local state for UI responsiveness, updated by Firebase listeners
  int _likeCount = 0;
  int _copyCount = 0;
  bool _isLiked = false;
  bool _isSaved = false;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    _initializeCardState();
  }

  void _initializeCardState() async {
    if (_currentUser == null) {
      // Handle case where user is not logged in, if necessary
      // For now, save button will be disabled effectively.
      // Fetch only public stats if user is not logged in
      _fetchPublicStats();
    } else {
      // Fetch public stats and user-specific saved status
      _fetchPublicStats();
      _fetchUserSavedStatus();
    }
  }

  void _fetchPublicStats() {
    // Listen to real-time updates for likes and copies
    _firestore.collection('item_stats').doc(widget.item.id).snapshots().listen((snapshot) {
      if (mounted) { // Check if the widget is still in the tree
        if (snapshot.exists) {
          final data = snapshot.data() as Map<String, dynamic>;
          setState(() {
            _likeCount = data['likes'] ?? 0;
            _copyCount = data['copies'] ?? 0;
            // Check if current user has liked this (if we stored likers' UIDs)
            // For simplicity, we are not storing individual likers here,
            // so _isLiked would need a different mechanism if not local toggle.
            // Let's assume _isLiked is toggled locally and reflects action,
            // while _likeCount is the global count.
          });
        } else {
          // Document doesn't exist, set defaults
          setState(() {
            _likeCount = 0;
            _copyCount = 0;
          });
        }
        if (_isLoading && _currentUser != null) { // only stop loading if user-specific data is also attempted
           // setState(() => _isLoading = false); // Moved to _fetchUserSavedStatus for accuracy
        } else if (_isLoading && _currentUser == null) {
          setState(() => _isLoading = false);
        }
      }
    }, onError: (error) {
       if (mounted) setState(() => _isLoading = false);
       print("Error fetching item stats: $error");
    });
  }

  void _fetchUserSavedStatus() {
    if (_currentUser == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
    }
    _firestore.collection('users').doc(_currentUser!.uid).snapshots().listen((snapshot) {
      if (mounted) {
        if (snapshot.exists) {
          final userData = snapshot.data() as Map<String, dynamic>;
          final List<dynamic> savedItems = userData['savedItems'] ?? [];
          setState(() {
            _isSaved = savedItems.contains(widget.item.id);
          });
        } else {
          setState(() {
            _isSaved = false;
          });
        }
         if (_isLoading) setState(() => _isLoading = false);
      }
    }, onError: (error) {
       if (mounted) setState(() => _isLoading = false);
       print("Error fetching user saved status: $error");
    });
  }


  Future<void> _toggleLike() async {
    // For this example, _isLiked is a local toggle for the icon state.
    // The actual like count is managed by increment/decrement.
    // A more robust system might store user IDs who liked an item.
    
    setState(() {
      _isLiked = !_isLiked;
      // Optimistically update local like count for immediate UI feedback
      // This will be corrected by the stream listener if Firebase operation fails
      // or if we decide to fetch individual like status from an array of likers.
      // For now, simple increment/decrement on button press.
      if (_isLiked) {
        _likeCount++;
      } else {
        if (_likeCount > 0) _likeCount--;
      }
    });

    final itemStatRef = _firestore.collection('item_stats').doc(widget.item.id);
    try {
      await itemStatRef.set({
        'likes': FieldValue.increment(_isLiked ? 1 : -1), // This is the robust way
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      print("Error updating likes: $e");
      // Revert optimistic update if Firebase call fails
      setState(() {
        _isLiked = !_isLiked;
         if (_isLiked) {
            _likeCount++;
          } else {
            if (_likeCount > 0) _likeCount--;
          }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update like. Please try again.')),
        );
      }
    }
  }

  Future<void> _handleCopy() async {
    final itemStatRef = _firestore.collection('item_stats').doc(widget.item.id);
    try {
      await itemStatRef.set({
        'copies': FieldValue.increment(1),
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Optimistically update UI for copy count
      // setState(() => _copyCount++); // Stream will update this

      await Clipboard.setData(ClipboardData(text: widget.item.name));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('\'${widget.item.name}\' copied to clipboard!')),
        );
      }
    } catch (e) {
      print("Error updating copies or copying to clipboard: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to copy. Please try again.')),
        );
      }
    }
  }

  Future<void> _toggleSave() async {
    if (_currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You need to be logged in to save items.')),
      );
      return;
    }

    final userDocRef = _firestore.collection('users').doc(_currentUser!.uid);
    final newSavedState = !_isSaved;

    try {
      if (newSavedState) {
        await userDocRef.set({
          'savedItems': FieldValue.arrayUnion([widget.item.id])
        }, SetOptions(merge: true));
      } else {
        await userDocRef.update({
          'savedItems': FieldValue.arrayRemove([widget.item.id])
        });
      }
      // UI will update via the stream listener for user document
      // setState(() => _isSaved = newSavedState); // Optimistic update, but stream is better
    } catch (e) {
      print("Error updating saved status: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update save status. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Card(
        margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
        child: const Padding(
          padding: EdgeInsets.all(16.0),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.item.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Like Button & Count
                Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        _isLiked ? Icons.favorite : Icons.favorite_border,
                        color: _isLiked ? Colors.redAccent : Theme.of(context).iconTheme.color,
                      ),
                      onPressed: _toggleLike,
                      tooltip: 'Like',
                    ),
                    Text('$_likeCount'),
                  ],
                ),

                // Copy Button & Count
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.copy_outlined),
                      onPressed: _handleCopy,
                      tooltip: 'Copy Name & Increment Count',
                    ),
                    Text('$_copyCount'),
                  ],
                ),

                // Save Button
                IconButton(
                  icon: Icon(
                    _isSaved ? Icons.bookmark : Icons.bookmark_border,
                    color: _isSaved ? Theme.of(context).colorScheme.primary : Theme.of(context).iconTheme.color,
                  ),
                  onPressed: _currentUser != null ? _toggleSave : null, // Disable if no user
                  tooltip: 'Save Item',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
