import '../tools/help_tool.dart';

/// How Salescheck works, for the Assistant's app_help tool. Written from the
/// screens' code with their English labels in quotes; the Assistant
/// translates. Keep an article in step when its screen changes.
const salescheckGuide = <AppHelpArticle>[
  AppHelpArticle(
    id: 'add-sale',
    title: 'Add a sale',
    keywords: ['add sale', 'new sale', 'sell', 'record sale', 'bill', 'entry', 'item', 'price', 'discount', 'walk-in'],
    body:
        'On Home, tap the "+" button at the bottom right. "New Sale" has three steps: "Items & Price", "Payment & Customer", "Photos & Notes"; move with "Next" and finish with "Save".\n'
        'Items: type "Product Name", "Cost Price" and "Selling Price" (all required), and optionally "Discount (%)"; changing "Final Price" works out the discount. For more items use "Add from products" (search or "Scan barcode") or "Add another item"; then "Subtotal", "Sale discount (%)" and "Final Price" show.\n'
        'Payment: choose "Paid" (pick "Cash" or "Online"; the customer is optional, leave it empty for a walk-in sale) or "Pay Later".\n'
        'The sale is saved with the current date and time.',
  ),
  AppHelpArticle(
    id: 'pay-later',
    title: 'Pay later, credit and part payment',
    keywords: ['pay later', 'credit', 'udhaar', 'udhar', 'baki', 'due', 'part payment', 'partial', 'advance', 'paid now'],
    body:
        'In "New Sale", step "Payment & Customer", choose "Pay Later": the customer will owe the money, so a customer is required ("Choose customer"; you can search or add a "New customer" with name and phone).\n'
        'If they pay part of it now, fill "Paid now" (less than the final price) and pick the "Method". The rest stays due and shows in their account.',
  ),
  AppHelpArticle(
    id: 'stock-check',
    title: 'Selling more than the stock left',
    keywords: ['not enough stock', 'out of stock', 'below zero', 'negative stock', 'block sale', 'warn'],
    body:
        'What happens depends on "When stock runs out" in Stock settings (or on the product). "Warn and allow" shows "Not enough stock" once and then lets the sale go through, so stock can go below zero. "Block sale" stops the sale and shows how many are left.',
  ),
  AppHelpArticle(
    id: 'sale-details',
    title: 'See, edit or delete a sale',
    keywords: ['edit sale', 'change sale', 'delete sale', 'remove sale', 'sale details', 'wrong sale', 'mistake', 'correct'],
    body:
        'Tap the sale on Home to open its details (items, "Pricing", "Customer", "Notes", photos).\n'
        'To change it, tap "Edit Sale". To delete it, open "Edit Sale" and tap the trash icon in the header; "Delete Sale?" asks first, and it cannot be undone.\n'
        'Editing a part-paid sale to "Paid" saves the rest as a payment made today.',
  ),
  AppHelpArticle(
    id: 'invoice',
    title: 'Share an invoice',
    keywords: ['invoice', 'receipt', 'bill', 'pdf', 'share', 'print', 'whatsapp', 'gst invoice', 'tax invoice'],
    body:
        'Tap the sale on Home, then "Share invoice". The app makes a PDF ("TAX INVOICE" when the shop has a GSTIN, otherwise "INVOICE") and opens the phone\'s share sheet, so you can send it on WhatsApp or save it. There is no separate print button; print from the shared PDF.\n'
        'Invoice numbers and prefix are set in Settings, "Business", "Shop profile".',
  ),
  AppHelpArticle(
    id: 'add-customer',
    title: 'Add a customer',
    keywords: ['add customer', 'new customer', 'customer', 'party', 'business customer', 'gstin', 'opening balance', 'phone'],
    body:
        'Go to the Customers tab and tap "+", "Add customer". Choose "Individual" or "Business".\n'
        '"Customer Name" and "Phone Number" are required. An Indian number must be 10 digits. If the number is already saved, the app says so and offers "Open existing".\n'
        'Optional: "Business Name", "GSTIN" (business; fills in PAN and state), "PAN", "Email", "Billing address", "Opening balance" (money they already owe you), "Notes".\n'
        'You can also add a customer while making a sale, from "Choose customer".',
  ),
  AppHelpArticle(
    id: 'edit-customer',
    title: 'Edit or delete a customer',
    keywords: ['edit customer', 'change customer', 'delete customer', 'remove customer', 'customer phone', 'archive'],
    body:
        'Open the customer from the Customers tab and tap the edit icon in the header. To delete, tap "Delete customer" inside the edit form. A customer with sales or payments is archived instead: hidden from the list, with their records kept.',
  ),
  AppHelpArticle(
    id: 'receive-payment',
    title: 'Receive a payment from a customer',
    keywords: ['receive payment', 'record payment', 'payment', 'collect', 'paid back', 'settle', 'clear due', 'jama'],
    body:
        'Open the customer and tap "Receive payment" (shown only when they owe money). It pays off the opening balance first, then the oldest pay-later sales. To pay one particular sale, open that sale on Home and tap "Receive payment" there.\n'
        'Fill "Amount" (it starts at the full due; it must be above zero and not more than the due), "Method" ("Cash" or "Online"), "Date" and an optional note.\n'
        'To undo a payment, open the customer, find it under "Payments" and tap its trash icon; that amount becomes due again.',
  ),
  AppHelpArticle(
    id: 'dues',
    title: 'See who owes money',
    keywords: ['who owes', 'dues', 'due', 'pending', 'outstanding', 'balance', 'baki', 'credit list'],
    body:
        'Customers tab: "Total Outstanding" at the top, and each customer shows how much is due or "Paid Off".\n'
        'Home: the "Pending" figure, and the "Pay Later" filter shows sales with money due.\n'
        'On a customer\'s page: "Amount due", "Remind" and "Statement".',
  ),
  AppHelpArticle(
    id: 'reminder',
    title: 'Send a payment reminder',
    keywords: ['remind', 'reminder', 'send reminder', 'sms', 'message', 'upi link', 'ask payment'],
    body:
        'Tap the bell icon next to a customer on the Customers tab, or "Remind" on the customer\'s page, or "Send Reminder" on a sale with money due. Then choose "Send SMS" or "Share". If the shop has a UPI ID in Shop profile, the message includes a "Pay via UPI" link.',
  ),
  AppHelpArticle(
    id: 'statement',
    title: 'Customer statement',
    keywords: ['statement', 'ledger', 'account', 'history', 'customer report', 'khata'],
    body:
        'Open the customer and tap "Statement". Choose a date range, one day, or the complete history; it shares a PDF.',
  ),
  AppHelpArticle(
    id: 'add-product',
    title: 'Add or edit a product',
    keywords: ['add product', 'new product', 'item', 'product', 'edit product', 'change price', 'price', 'cost', 'gst rate', 'hsn', 'unit', 'service'],
    body:
        'Go to the Products tab and tap "+", "Add product". To edit, tap the product.\n'
        '"Product Name" is required and must be unique. "Type": "Track stock", "No stock" or "Service". "Cost Price" and "Selling Price" are optional and show the "Margin". Optional "GST rate", "HSN code" ("SAC code" for a service) and "Barcode".\n'
        'For "Track stock": "In stock", "Unit" (pcs, kg, m, l, box) and "Stock rules". Products have no photos.',
  ),
  AppHelpArticle(
    id: 'stock',
    title: 'Add stock or change stock quantity',
    keywords: ['add stock', 'stock', 'quantity', 'inventory', 'restock', 'update stock', 'increase stock'],
    body:
        'Open the product on the Products tab and use "Add stock" (+ or −) to change the quantity. When you buy stock from a supplier, record a purchase instead (Settings, "Business", "Purchases"): saving it adds the stock.',
  ),
  AppHelpArticle(
    id: 'delete-product',
    title: 'Delete a product',
    keywords: ['delete product', 'remove product'],
    body:
        'Open the product and tap "Delete product". Past sales keep their records.',
  ),
  AppHelpArticle(
    id: 'barcode',
    title: 'Scan a barcode',
    keywords: ['barcode', 'scan', 'scanner', 'qr'],
    body:
        'On the Products tab, the scan button in the header opens a product by its barcode; an unknown code offers "Add product". When adding a product, the "Barcode" field has a scan button. In a sale, "Add from products" has "Scan barcode".',
  ),
  AppHelpArticle(
    id: 'stock-settings',
    title: 'Stock settings and low-stock alert',
    keywords: ['stock settings', 'low stock', 'threshold', 'alert', 'reserve', 'block sale', 'warn and allow', 'low-stock card'],
    body:
        'On the Products tab, tap the sliders button for "Stock settings": "When stock runs out" ("Warn and allow" or "Block sale"), "Default low-stock alert" (5 to start), "Default reserve" (with "Block sale"), "Show low-stock card on Home", "New products track stock". Tap "Done".\n'
        'One product can have its own rule: open it and change "Stock rules" ("Low-stock alert at", "When stock runs out", "Keep in reserve").',
  ),
  AppHelpArticle(
    id: 'low-stock-home',
    title: 'Low-stock card on Home',
    keywords: ['low stock card', 'products low on stock', 'badge', 'home card'],
    body:
        'Home shows how many products are low, out of stock or below zero. Tap it to see them on Products under "Low stock". It hides when nothing is low, or when "Show low-stock card on Home" is off in Stock settings.',
  ),
  AppHelpArticle(
    id: 'analytics',
    title: 'Analytics and reports',
    keywords: ['analytics', 'report', 'profit', 'revenue', 'chart', 'top products', 'export', 'monthly', 'weekly'],
    body:
        'Open the Analytics tab. Pick "Today", "Weekly" (last 7 days) or "Monthly" (this month), or use the calendar button for "Date Range", "Pick a Specific Date" or "Complete History".\n'
        'It shows "Revenue", "Profit", "Transactions", "Expenses", "Net profit", the "Profit Trend", "Payment Methods" and "Top products". "Export PDF" shares the report.',
  ),
  AppHelpArticle(
    id: 'purchases',
    title: 'Record a purchase from a supplier',
    keywords: ['purchase', 'buy stock', 'supplier', 'vendor', 'bill number', 'stock purchase'],
    body:
        'Go to Settings, "Business", "Purchases" and tap "+". Use "Add item" to pick products (or type a new one) with "Quantity" and "Unit cost". Also "Update product cost price", "Date", "Payment Method", and optional supplier, bill number and notes. Saving adds the stock.\n'
        'A purchase cannot be edited; delete it from its details and the stock is taken back out.',
  ),
  AppHelpArticle(
    id: 'expenses',
    title: 'Record an expense',
    keywords: ['expense', 'rent', 'salary', 'electricity', 'transport', 'kharcha', 'cost', 'spending'],
    body:
        'Go to Settings, "Business", "Expenses" and tap "+". Fill "Amount", "Category" (Rent, Salary, Transport, Electricity, Supplies, Other), "Payment Method", "Date" and notes. Expenses are shown by month. Tap one to edit or delete it. Expenses count in Analytics under "Net profit".',
  ),
  AppHelpArticle(
    id: 'shop-profile',
    title: 'Shop profile, GSTIN, UPI and invoice numbers',
    keywords: ['shop profile', 'business name', 'shop name', 'gstin', 'gst', 'upi', 'invoice number', 'invoice prefix', 'address'],
    body:
        'Go to Settings, "Business", "Shop profile": "Business Name", "Owner Name", "Phone Number", "Email", "Address", "GSTIN" (fills in "State"), "UPI ID" (like name@bank, used in reminders), "Invoice prefix" and "Next invoice number" (goes up by one with each sale).',
  ),
  AppHelpArticle(
    id: 'language-currency',
    title: 'Change language, currency or number format',
    keywords: ['language', 'hindi', 'bengali', 'assamese', 'english', 'currency', 'rupee', 'dollar', 'number format', 'lakh', 'crore'],
    body:
        'Go to Settings, "Preferences". "Language": English, Hindi, Bengali or Assamese. "Currency": INR or USD. "Number Format": Indian (K, L, Cr) or International (K, M, B). The app follows the phone\'s light or dark mode; there is no theme setting.',
  ),
  AppHelpArticle(
    id: 'backup',
    title: 'Back up and restore data',
    keywords: ['backup', 'back up', 'restore', 'google drive', 'sync', 'new phone', 'data safe', 'lost data'],
    body:
        'Go to Settings, "Backup & Restoration" and connect Google Drive. Then "Auto-Sync" (off, daily, weekly or monthly), "Backup Now", and "Restore Data" to pick a backup. On a new phone, install Salescheck, connect the same Google account and restore. Assistant chats and API keys are not backed up.',
  ),
  AppHelpArticle(
    id: 'home-dates',
    title: 'See sales for another day or period',
    keywords: ['date', 'yesterday', 'other day', 'period', 'calendar', 'history', 'past sales', 'old sales'],
    body:
        'On Home, tap a day in the date strip. The first button shows "Complete History". The calendar button opens "Date Range", "Pick a Specific Date" or "Complete History"; tap the ✕ on a range to go back to today.',
  ),
  AppHelpArticle(
    id: 'search',
    title: 'Search sales',
    keywords: ['search', 'find sale', 'look up'],
    body:
        'The search button on Home finds sales by product or item name, within the dates selected on Home. To find a customer, use the Customers tab.',
  ),
  AppHelpArticle(
    id: 'assistant',
    title: 'Using the Assistant',
    keywords: ['assistant', 'ai', 'chat', 'voice', 'speak', 'mic', 'provider', 'api key', 'premium', 'chat history', 'confirm'],
    body:
        'Open it with the Assistant button on Home\'s header. Type or tap the mic to speak. Questions are answered straight away; a change (sale, customer, payment) shows a card and only happens when you tap "Confirm".\n'
        'AI chat is part of Salescheck Premium and uses your own AI provider and API key (Gemini, ChatGPT, Claude, Grok, OpenRouter or any OpenAI-compatible one). The key stays on this device and chats go straight to that provider.\n'
        'The sliders button opens "Assistant settings": "Your providers" ("Add provider", or tap one to use it) and "Chat history" ("Keep chat history", "Delete all chats"). The clock button opens saved chats; the pencil starts a new chat.',
  ),
];
