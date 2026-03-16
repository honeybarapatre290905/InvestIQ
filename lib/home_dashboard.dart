import 'package:flutter/material.dart';

class InvestIQDashboard extends StatelessWidget {
  const InvestIQDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: Icon(Icons.menu),
        title: Text(
          "InvestIQ",
          style: TextStyle(
            color: Colors.green,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          Icon(Icons.notifications),
          SizedBox(width: 10),
          Icon(Icons.search),
          SizedBox(width: 10),
          CircleAvatar(
            backgroundColor: Colors.blue,
            child: Icon(Icons.person),
          ),
          SizedBox(width: 10)
        ],
      ),

      body: SingleChildScrollView(
        child: Column(
          children: [

            /// Banner
            Container(
              height: 120,
              margin: EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Colors.green[800],
              ),
              child: Center(
                child: Text(
                  "Market Insights",
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              ),
            ),

            /// Options Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  optionCard("Loan Against MF"),
                  optionCard("Gold Loan"),
                  optionCard("Top News"),
                ],
              ),
            ),

            SizedBox(height: 20),

            /// Market Dashboard Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Markets Dashboard",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),

            SizedBox(height: 10),

            /// Stock List
            stockTile("SENSEX", "78,918.90", "-1.37%"),
            stockTile("NIFTY 50", "24,450.45", "-1.27%"),
            stockTile("NIFTY BANK", "57,783.25", "-2.15%"),
            stockTile("NIFTY MIDCAP", "57,393.35", "-0.69%"),
          ],
        ),
      ),

      /// Bottom Navigation
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.black,
        selectedItemColor: Colors.green,
        unselectedItemColor: Colors.white70,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
          BottomNavigationBarItem(icon: Icon(Icons.show_chart), label: "Markets"),
          BottomNavigationBarItem(icon: Icon(Icons.lightbulb), label: "Ideas"),
          BottomNavigationBarItem(icon: Icon(Icons.article), label: "News"),
          BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet), label: "Portfolio"),
        ],
      ),
    );
  }

  /// Option Card
  Widget optionCard(String text) {
    return Container(
      width: 110,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white30),
      ),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  /// Stock Tile
  Widget stockTile(String name, String price, String change) {
    return ListTile(
      leading: Icon(Icons.show_chart, color: Colors.green),
      title: Text(name, style: TextStyle(color: Colors.white)),
      subtitle: Text("Updated: Mar 06",
          style: TextStyle(color: Colors.white60)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(price, style: TextStyle(color: Colors.white)),
          Text(change, style: TextStyle(color: Colors.red)),
        ],
      ),
    );
  }
}