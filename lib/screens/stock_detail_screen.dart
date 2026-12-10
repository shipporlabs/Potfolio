import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../services/stocks_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/asset_detail.dart';
import '../widgets/brand.dart';
import '../widgets/hi.dart';
import '../widgets/pill_button.dart';
import '../widgets/stock_widgets.dart';
import 'create_pot_screen.dart';
import 'trade_sheet.dart';

class StockDetailScreen extends StatefulWidget {
  final Stock stock;
  const StockDetailScreen({super.key, required this.stock});
  @override
  State<StockDetailScreen> createState() => _StockDetailScreenState();
}

class _StockDetailScreenState extends State<StockDetailScreen> {
  static const _ranges = ['1W', '1M'];
  static const _days = [6, 0];
  int _r = 1;
  late Future<HistoryResult> _hist;

  Stock get stock => widget.stock;

  @override
  void initState() {
    super.initState();
    _hist = context.read<AppState>().stocks.history(stock);
  }

  List<double> _slice(List<double> pts) {
    final n = _days[_r];
    if (n == 0 || pts.length <= n) return pts;
    return pts.sublist(pts.length - n);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final watching = s.watchlist.contains(stock.symbol);
    final canTrade = stock.investable && AppConfig.tradingEnabled;
    return FutureBuilder<HistoryResult>(
      future: _hist,
      builder: (context, snap) {
        final pts = snap.data?.points ?? const <double>[];
        final last = pts.isNotEmpty ? pts.last : null;
        final shown = _slice(pts);
        final priceText = stock.price != null
            ? money(stock.price!, stock.currency)
            : last != null
                ? money(last, stock.currency)
                : (snap.connectionState == ConnectionState.waiting ? '…' : 'Price unavailable');
        final change = stock.changePct ?? (shown.length >= 2 && shown.first != 0 ? (shown.last - shown.first) / shown.first * 100 : null);
        final note = stock.price == null && last != null
            ? 'Last close'
            : (stock.priceAt != null ? 'as of ${DateFormat('d MMM, HH:mm').format(stock.priceAt!.toLocal())}' : null);
        return AssetDetailView(
          leading: StockLogo(url: stock.logo, fallback: stock.name, size: 48),
          title: stock.name,
          subtitle: '${stock.symbol} · ${stock.market.label}',
          priceText: priceText,
          priceNote: note,
          change: change,
          changeLabel: stock.changePct != null ? 'today' : _ranges[_r],
          series: shown,
          emptyChart: snap.connectionState == ConnectionState.waiting ? 'Loading chart…' : (snap.data?.message ?? 'No chart for this stock yet.'),
          ranges: pts.length > 10 ? _ranges : const [],
          rangeIndex: _r,
          onRange: (i) => setState(() => _r = i),
          watching: watching,
          onWatch: () => s.toggleWatch(stock.symbol),
          holding: canTrade ? _Holding(stock: stock) : null,
          facts: [
            ('Market', '${stock.market.flag} ${stock.market.label}'),
            ('Exchange', stock.exchange),
            ('Sector', stock.sector.isEmpty ? '—' : stock.sector[0].toUpperCase() + stock.sector.substring(1)),
            ('On Base', stock.investable ? 'Yes, tokenized' : 'Not yet'),
            if (stock.contract != null && stock.contract!.isNotEmpty) ('Contract', '${stock.contract!.substring(0, 6)}…${stock.contract!.substring(stock.contract!.length - 4)}'),
          ],
          body: [
            if (stock.investable) ...[
              const SizedBox(height: 14),
              const GuardianNote('A tokenized stock tracks a real share held by a custodian. It gives price exposure, not voting rights.', title: 'Good to know'),
            ],
            if (stock.contract != null && stock.contract!.isNotEmpty)
              TextButton(
                onPressed: () => launchUrl(Uri.parse('${AppConfig.explorer.replaceAll('sepolia.', '')}/token/${stock.contract}'), mode: LaunchMode.externalApplication),
                child: const Text('View token on Basescan'),
              ),
          ],
          footnote: disclaimer,
          actions: canTrade
              ? [_TradeActions(stock: stock)]
              : [
                  if (stock.investable)
                    PillButton('Build a pot', icon: Hi.sparkles, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CreatePotScreen(preselect: stock))))
                  else
                    PillButton(watching ? 'On your watchlist' : 'Add to watchlist', style: PillStyle.outline, onTap: () => s.toggleWatch(stock.symbol)),
                ],
        );
      },
    );
  }
}

class _Holding extends StatelessWidget {
  final Stock stock;
  const _Holding({required this.stock});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return FutureBuilder<BigInt?>(
      future: s.holding(stock),
      builder: (context, snap) {
        final held = snap.data ?? BigInt.zero;
        if (held <= BigInt.zero) return const SizedBox.shrink();
        final u = units(held, stock.decimals);
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            HIcon(Hi.wallet, color: PColors.blue),
            const SizedBox(width: 12),
            Expanded(child: Text('You hold ${fmtUnits(u)} ${stock.symbol}', style: const TextStyle(fontWeight: FontWeight.w800))),
            if (stock.price != null) Text(money(u * stock.price!), style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
        );
      },
    );
  }
}

/// Sell (only if you hold it) and Buy, as matching pills.
class _TradeActions extends StatelessWidget {
  final Stock stock;
  const _TradeActions({required this.stock});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return FutureBuilder<BigInt?>(
      future: s.holding(stock),
      builder: (context, snap) {
        final held = (snap.data ?? BigInt.zero) > BigInt.zero;
        return Row(children: [
          if (held) ...[
            Expanded(child: PillButton('Sell', style: PillStyle.outline, onTap: () => showTradeSheet(context, stock, buy: false))),
            const SizedBox(width: 10),
          ],
          Expanded(flex: held ? 1 : 2, child: PillButton('Buy ${stock.symbol}', style: PillStyle.blue, onTap: () => showTradeSheet(context, stock, buy: true))),
        ]);
      },
    );
  }
}
