import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mosaic/models/item.dart';
import 'package:mosaic/provider/mosaic_data.dart';
import 'package:mosaic/styles/app_styles.dart';
import 'package:provider/provider.dart';

class SearchTile extends StatefulWidget {
  const SearchTile({super.key, required this.index, this.targetStatus});

  final int index;
  final ItemStatus? targetStatus;

  @override
  State<SearchTile> createState() => _SearchTileState();
}

class _SearchTileState extends State<SearchTile> {
  @override
  Widget build(BuildContext context) {
    return Consumer<MosaicData>(
      builder: (context, mosaicData, child) {
        final Item item = mosaicData.searchResults[widget.index];
        return ListTile(
          minTileHeight: AppStyles.thumbSizeHeight,
          leading: item.thumb == null
              ? AppStyles.thumbPlaceholderImage
              : CachedNetworkImage(
                  width: AppStyles.thumbSizeWidth,
                  height: AppStyles.thumbSizeHeight,
                  imageUrl: item.thumb!,
                  fadeInDuration: const Duration(milliseconds: 120),
                  fadeOutDuration: const Duration(milliseconds: 120),
                  placeholder: (context, url) =>
                      AppStyles.thumbPlaceholderImage,
                  errorWidget: (context, url, error) =>
                      AppStyles.thumbPlaceholderImage,
                ),
          title: Text(item.name, style: AppStyles.normalPrimary),
          subtitle: Row(
            children: [
              Icon(
                Item.getCategoryIcon(item.itemCategory),
                color: AppStyles.veryLightGrey,
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(6.0),
                  child: Text(item.shortDesc, style: AppStyles.normalSecundary),
                ),
              ),
            ],
          ),
          trailing: IconButton(
            onPressed: () async {
              if (item.isAdded) {
                showDeletePopUp(item);
              } else {
                await context.read<MosaicData>().addOrUpdateItem(
                  item,
                  status: widget.targetStatus,
                );
              }
            },
            icon: Icon(
              color: item.isAdded ? Colors.red : AppStyles.blue,
              item.isAdded ? Icons.delete : Icons.add,
            ),
          ),
        );
      },
    );
  }

  void showDeletePopUp(Item item) {
    showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          'Warning',
          style: AppStyles.h2,
          textAlign: TextAlign.center,
        ),
        content: Text('Are you sure to delete the item?', style: AppStyles.h3),
        actions: <Widget>[
          TextButton(
            style: AppStyles.buttonStyle,
            onPressed: () => Navigator.pop(context, 'Cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: AppStyles.buttonStyleWarning,
            onPressed: () async {
              await context.read<MosaicData>().deleteItemApiId(item);
              if (!context.mounted) return;
              Navigator.pop(context, "Yes");
            },
            child: const Text('Yes'),
          ),
        ],
      ),
    );
  }
}
