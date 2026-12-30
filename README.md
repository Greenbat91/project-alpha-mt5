# Project Alpha (MT5)

Two open-source Expert Advisors (trading bots) for MetaTrader 5, written in MQL5. The focus is on readable code and strict risk control, so other people can learn from it, test it and improve it.

**Status:** early stage and still being tested. No profit is claimed or promised. I'm David. I run a food truck and build this bot in my spare time. I've tested it on [demo / live / Strategy Tester] with [EURUSD]. Next I want to improv.

## The bots

| File | Version | Style |
| --- | --- | --- |
| `Experts/ProjectAlphaScalp_v0.4.2.mq5` | 0.4.2 | Mean reversion. Designed for EURUSD on the M5 chart. |
| `Experts/ProjectAlphaLite_v0.3.0.mq5` | 0.3.0 | Trend and momentum, with an H4 trend filter. |

### Project Alpha Scalp

- **Buy:** the last closed candle touches the lower Bollinger Band and RSI is 30 or below.
- **Sell:** the last closed candle touches the upper Bollinger Band and RSI is 70 or above.
- **Target:** the middle band. Trades are skipped if it is too close for the minimum reward-to-risk.
- **Stands aside** when the H1 trend is strong (ADX above 28) or volatility spikes.

### Project Alpha Lite

- EMA 20/50 trend direction, with RSI and ADX confirmation.
- Pullback and momentum entries.
- An H4 regime filter that skips flat, choppy markets.

## Risk controls

These are the default settings in Project Alpha Scalp:

- Position size worked out from 0.5% of equity per trade
- Combined open risk capped at 1% of equity
- Stop loss based on ATR
- Daily loss limit of 3%
- Pause after 3 losing trades in a row
- Spread cap and trading-hours filter
- News filter using the MT5 economic calendar

## Install

1. In MetaTrader 5, choose **File > Open Data Folder**.
2. Copy the `.mq5` files into `MQL5/Experts`.
3. Open a file in MetaEditor and press **F7** to compile it.
4. In MT5, refresh **Expert Advisors** in the Navigator and drag the bot onto a chart.
5. Use the **Strategy Tester** first, then a **demo account**.

## Known limits

- MT5 does not allow live economic calendar access in the Strategy Tester, so the news filter does nothing there unless you supply your own CSV file.
- Trading hours use your broker's server time, so check them for your broker.
- Backtest results do not predict live results.

## Contributing

Bug reports, test results and pull requests are welcome. For test results, please include the broker type, symbol, timeframe, date range and settings. Never post your account number or password.

## Risk warning

This software is for education and research. It is not financial advice. Trading leveraged products such as forex can lose money quickly. You use this code at your own risk.

## Licence

MIT. See [LICENSE](LICENSE).
