import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:zforce/data/models/attendance_models.dart';
import 'package:zforce/data/models/visit_report.dart';
import '../models/doctor.dart' show Doctor;
import '../models/doctor_brand_priority_models.dart' show PathfinderPdfStatus;
import '../models/new_doctor.dart' show MclPdfStatus;
import '../models/tour_plan.dart' show TourPlan;
import '../models/user_model.dart';
import '../models/campaign_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TourPlanReasonItem {
  final int id;
  final String reasonType;
  final String reasonText;
  final bool isOther;
  final int sortOrder;

  TourPlanReasonItem({
    required this.id,
    required this.reasonType,
    required this.reasonText,
    required this.isOther,
    required this.sortOrder,
  });

  factory TourPlanReasonItem.fromJson(Map<String, dynamic> json) {
    final text = (json['reason_text'] ??
            json['reason'] ??
            json['name'] ??
            json['title'] ??
            json['text'] ??
            '')
        .toString()
        .trim();
    return TourPlanReasonItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      reasonType: json['reason_type']?.toString() ?? '',
      reasonText: text,
      isOther: json['is_other'] == true ||
          json['is_other'] == 1 ||
          text.toLowerCase() == 'other',
      sortOrder: int.tryParse(json['sort_order']?.toString() ?? '0') ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TourPlanReasonItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          reasonType == other.reasonType &&
          reasonText == other.reasonText;

  @override
  int get hashCode => Object.hash(id, reasonType, reasonText);
}

class ApiService {
  // Android Emulator uses 10.0.2.2. For Real Device use your PC IP (e.g., 192.168.1.5)
  static const String baseUrl = 'https://zorvia.globalspace.in/api';

  static List<CampaignFieldDefinition>? _cachedCampaignFields;
  static final Map<String, Map<String, dynamic>> _cachedMonthlyPlans = {};
  static final Map<String, List<String>> _cachedTourPlanReasons = {};
  static final Map<String, List<TourPlanReasonItem>> _cachedReasonItems = {};

  String _errorMessageFromBody(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {}
    return body;
  }

  Future<List<dynamic>> getVisitsByDate(String date) async {
    // API Endpoint: /api/visits?date=2026-02-04
    final url = Uri.parse('$baseUrl/app/new/visits?date=$date');
    final headers = await _getHeaders();

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      final jsonResponse = json.decode(response.body);
      // Return the list inside 'data', or empty list if null
      return jsonResponse['data'] ?? [];
    } else {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  // --- LOGIN ---
  Future<Map<String, dynamic>> login(String empId, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/login'), // Adjust endpoint if needed
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': empId,
          'password': password,
          'platform': 'web',
        }),
      );

      final responseData = jsonDecode(response.body);

      // Check logic based on your JSON structure
      if (response.statusCode == 200 && responseData['error'] == false) {
        // 1. Extract the 'data' object
        final data = responseData['data'];

        // 2. Return the needed parts
        return {
          'token': data['token'],
          'user': data['user'], // This is the raw Map
        };
      } else {
        throw Exception(responseData['message'] ?? 'Login Failed');
      }
    } catch (e) {
      if (e.toString().startsWith('Exception:')) {
        rethrow;
      }
      throw Exception('Network Error: $e');
    }
  }

  Future<Map<String, dynamic>> loginadmin(String empId, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/loginadmin'), // Adjust endpoint if needed
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': empId, 'password': password}),
      );

      final responseData = jsonDecode(response.body);

      // Check logic based on your JSON structure
      if (response.statusCode == 200 && responseData['error'] == false) {
        // 1. Extract the 'data' object
        final data = responseData['data'];

        // 2. Return the needed parts
        return {
          'token': data['token'],
          'user': data['user'], // This is the raw Map
        };
      } else {
        throw Exception(responseData['message'] ?? 'Login Failed');
      }
    } catch (e) {
      if (e.toString().startsWith('Exception:')) {
        rethrow;
      }
      throw Exception('Network Error: $e');
    }
  }

  // --- SAVE SESSION ---
  Future<void> saveSession(String token, User user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await prefs.setString(
      'user_data',
      jsonEncode(user.toJson()),
    ); // Save User object as string
  }

  // --- GET SAVED USER ---
  Future<User?> getUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userString = prefs.getString('user_data');
    if (userString != null) {
      return User.fromJson(jsonDecode(userString));
    }
    return null;
  }

  // --- CHECK TOKEN ---
  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token');
  }

  // --- LOGOUT ---
  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  // --- AUTH HELPERS ---
  Future<Map<String, String>> _getHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // --- 1. TOUR PLANS ---
  // Update this method to return 'TourPlan' instead of 'void'
  Future<TourPlan> addTourPlan(Map<String, dynamic> tpData) async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/tour-plans'),
      headers: await _getHeaders(),
      body: jsonEncode(tpData),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      // Parse the response to get the ID back from the server
      final data = jsonDecode(response.body);
      // Assuming your API returns the created plan in a 'data' key or directly
      return TourPlan.fromJson(data['data'] ?? data);
    } else {
      throw Exception('Failed to add TP: ${response.body}');
    }
  }

  // --- 3. DOCTORS ---
  Future<List<dynamic>> getDoctors() async {
    final response = await http.get(
      Uri.parse('$baseUrl/app/doctors'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body); // Returns list of doctors
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  // --- 4. VISITS (REPORTING) ---

  // Submit Single Visit
  Future<void> submitVisit(Map<String, dynamic> visitData) async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/new/visits'),  //new endpoint
      headers: await _getHeaders(),
      body: jsonEncode(visitData),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  // Get Today's Visits (For Daily Summary Screen)
  Future<List<dynamic>> getTodayVisits() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/app/new/visits/today'), // new endpoint
        headers: await _getHeaders(),
      );

      print("Visits API Body: ${response.body}"); // DEBUG PRINT

      if (response.statusCode == 200) {
        final dynamic body = jsonDecode(response.body);

        // CASE 1: The API returns a List directly -> [...]
        if (body is List) {
          return body;
        }
        // CASE 2: The API returns a Map with a 'data' key -> {"data": [...]}
        // (This is the most common Laravel format)
        else if (body is Map<String, dynamic>) {
          if (body.containsKey('data') && body['data'] is List) {
            return body['data'];
          } else {
            // Sometimes API returns empty map or error, return empty list to prevent crash
            print("Warning: API returned a Map but 'data' was not a List.");
            return [];
          }
        }
      }
      return [];
    } catch (e) {
      print("Error fetching visits: $e");
      return []; // Return empty list on error to keep app running
    }
  }

  // Final Day Submit
  // Future<void> submitDayFinal() async {
  //   final response = await http.post(
  //     Uri.parse('$baseUrl/app/visits/submit-day'),
  //     headers: await _getHeaders(),
  //   );
  //   if (response.statusCode != 200) {
  //     throw Exception('Failed to submit day');
  //   }
  // }
  Future<void> submitDayFinal({
    String? date,
    required int chemistCount,
    String? chemistRemark,
  }) async {
    // Use your existing baseUrl variable mechanism
    // Ensure the endpoint path matches your Laravel route (e.g., /visits/submit-day)
    final url = Uri.parse('$baseUrl/app/new/visits/submit-day');  // new endpoint
    final headers = await _getHeaders();
    final Map<String, dynamic> requestData = {'chemist_count': chemistCount};
    if (date != null) {
      requestData['date'] = date;
    }
    if (chemistRemark != null && chemistRemark.trim().isNotEmpty) {
      requestData['chemist_remark'] = chemistRemark.trim();
    }
    final body = json.encode(requestData);
    // If date is provided, send it. Otherwise, send empty JSON (backend usually assumes 'today')
    // final body = date != null ? json.encode({'date': date}) : json.encode({});

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode != 200) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  // --- DOCTORS ---
  Future<List<dynamic>> searchDoctors(String query) async {
    final uri = Uri.parse(
      '$baseUrl/app/doctors',
    ).replace(queryParameters: {'search': query});
    final response = await http.get(uri, headers: await _getHeaders());

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> addDoctor(Map<String, dynamic> doctorData) async {
    // CHANGED TO DYNAMIC
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctors'),
      headers: await _getHeaders(),
      body: jsonEncode(doctorData),
    );

    if (response.statusCode != 201) {
      throw Exception('Failed to add doctor');
    }
  }

  Future<void> updateDoctor(Map<String, dynamic> doctorData) async {
    // CHANGED TO DYNAMIC
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctors'),
      headers: await _getHeaders(),
      body: jsonEncode(doctorData),
    );

    if (response.statusCode != 201) {
      throw Exception('Failed to add doctor');
    }
  }

  Future<List<dynamic>> getProducts({int? employeeId}) async {
    try {
      final uri = employeeId != null
          ? Uri.parse('$baseUrl/app/products').replace(
              queryParameters: {'employee_id': employeeId.toString()},
            )
          : Uri.parse('$baseUrl/app/products');
      final response = await http.get(
        uri,
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final dynamic body = jsonDecode(response.body);

        // CASE 1: API returns a direct List -> [...]
        if (body is List) {
          return body;
        }
        // CASE 2: API returns a Map with a 'data' key -> {"data": [...]}
        // This is what is causing your current error
        else if (body is Map<String, dynamic>) {
          if (body.containsKey('data') && body['data'] is List) {
            return body['data'];
          }
        }
      }
      return [];
    } catch (e) {
      print("Error fetching products: $e");
      return [];
    }
  }

  Future<List<dynamic>> getJointWorkList() async {
    final response = await http.get(
      Uri.parse('$baseUrl/app/team/joint-work'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    return [];
  }

  Future<List<dynamic>> getExternalLinks({String? employeeCode}) async {
    // Send employee code to /links so backend can prepare the final URLs.
    final uri = employeeCode == null || employeeCode.isEmpty
        ? Uri.parse('$baseUrl/links')
        : Uri.parse('$baseUrl/links').replace(
            queryParameters: {'employee_code': employeeCode},
          );
    final response = await http.get(uri);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Failed to load links');
  }

  // Get current status on app load (to restore state)
  Future<Map<String, dynamic>> getAttendanceStatus() async {
    final response = await http.get(
      Uri.parse('$baseUrl/app/attendance/status'),
      headers: await _getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(
        response.body,
      ); // returns {status: "Working", data: {...}}
    }
    return {'status': 'Open'}; // Default fallback
  }

  Future<void> checkIn() async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/attendance/check-in'),
      headers: await _getHeaders(),
    );
    if (response.statusCode != 200) throw Exception('Check-in Failed');
  }

  Future<void> toggleBreak() async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/attendance/break'),
      headers: await _getHeaders(),
    );
    if (response.statusCode != 200) throw Exception('Break Toggle Failed');
  }

  Future<void> checkOut() async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/attendance/check-out'),
      headers: await _getHeaders(),
    );
    if (response.statusCode != 200) throw Exception('Check-out Failed');
  }
  // --- REPORTING ---

  // Submit Single Visit
  Future<void> saveVisit(Map<String, dynamic> visitData) async {
    // visitData should match:
    // {
    //   "doctor_name": "Dr. Smith",
    //   "remarks": "Met",
    //   "worked_with": ["Amit (ASM)"],
    //   "products": [{"name": "Para", "pob": 10, "sample": 0}]
    // }

    final response = await http.post(
      Uri.parse('$baseUrl/app/new/visits'), // updated endpoint changed from /app/visits
      headers: await _getHeaders(),
      body: jsonEncode(visitData),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> updateVisit(String id, Map<String, dynamic> data) async {
    final response = await http.put(
      Uri.parse('$baseUrl/app/new/visits/$id'), // old Endpoint: /api/app/visits/{id}
      headers: await _getHeaders(),
      body: jsonEncode(data),
    );
    if (response.statusCode != 200) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> deleteVisit({
    required String doctorId,
    required String visitDate,
  }) async {
    final uri = Uri.parse('$baseUrl/app/new/visits').replace(
      queryParameters: {
        'doctor_id': doctorId,
        'visit_date': visitDate,
      },
    );
    final int? parsedDoctorId = int.tryParse(doctorId.trim());
    final response = await http.delete(
      uri,
      headers: await _getHeaders(),
      body: jsonEncode({
        'doctor_id': parsedDoctorId ?? doctorId,
        'visit_date': visitDate,
      }),
    );

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  // --- SPECIALITIES ---
  Future<List<String>> getSpecialities() async {
    // Replace with actual API call if you have one:
    // final response = await http.get(Uri.parse('$baseUrl/specialities'), headers: await _getHeaders());

    // For now, returning a simulated API delay with data
    await Future.delayed(const Duration(milliseconds: 500));
    return [
      "Consulting Physician",
      "Orthopedicians",
      "ENT",
      "Chest Physician",
      "Paediatrician",
      "Gen. Practitioner",
      "Gynaecologist",
      "Cardiologist",
      "Diabetologist",
      "Endocrinologist",
      "Gen. Surgeon",
      "INTSV/ ANESTH.",
      "PLASTIC SURGEON",
      "BURN SPL.",
      "DIAB. FOOT SUR",
      "HEMATOLOGISTS",
      "PROCTOLOGIST",
      "HEPATOLOGISTS",
      "PED ENDOCRINOLOGIST",
      "ONCO PHY/SUR",
      "NEPHROLOGIST",
      "RHEUMATOLOGIST",
      "NEUROLOGIST",
      "Dentists",
      "GASTRO PHY/SUR",
      "PAIN SPECIALIST",
      "SPINE SURGEON",
      "Others (BAMS / BHMS)",
    ];
  }

  Future<List<VisitReport>> getDoctorHistory(String doctorId) async {
    // Encode the doctor name to handle spaces properly
    final url = Uri.parse(
      '$baseUrl/app/new/visits/history?doctorId=${Uri.encodeComponent(doctorId)}',
    );

    try {
      final response = await http.get(url, headers: await _getHeaders());

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Assuming API returns { "data": [ ...list of reports... ] }
        final List<dynamic> historyJson = data['data'];
        return historyJson.map((json) => VisitReport.fromJson(json)).toList();
      } else {
        throw Exception("Failed to load history");
      }
    } catch (e) {
      throw Exception("Network Error: $e");
    }
  }

  // --- CHANGE PASSWORD ---

  Future<void> changePassword(String newPassword) async {
    final url = Uri.parse(
      '$baseUrl/app/change-password',
    ); // Ensure this route exists in Laravel

    try {
      final response = await http.post(
        url,
        headers: await _getHeaders(),
        body: jsonEncode({'new_password': newPassword}),
      );

      if (response.statusCode != 200) {
        final resp = jsonDecode(response.body);
        throw Exception(resp['message'] ?? "Failed to change password");
      }
    } catch (e) {
      throw Exception("Network Error: $e");
    }
  }

  Future<List<TourPlan>> getTourPlans(DateTime month, {int? userId}) async {
    final monthStr = DateFormat('yyyy-MM').format(month);

    // Construct URL with month
    String url = '$baseUrl/app/tour-plans?month=$monthStr';

    // Append user_id if provided (Manager viewing Subordinate)
    if (userId != null) {
      url += '&user_id=$userId';
    }

    final response = await http.get(
      Uri.parse(url),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body)['data'] as List;
      return data.map((e) => TourPlan.fromJson(e)).toList();
    } else {
      throw Exception("Failed to load plans");
    }
  }

  Future<void> saveTourPlan(
    DateTime date,
    List<int> doctorIds, {
    int? userId,
  }) async {
    // 1. Prepare base data
    final Map<String, dynamic> bodyData = {
      'plan_date': DateFormat('yyyy-MM-dd').format(date),
      'doctor_ids': doctorIds,
    };

    // 2. Add userId if planning for a subordinate
    if (userId != null) {
      bodyData['user_id'] = userId;
    }

    // 3. Send Request
    final response = await http.post(
      Uri.parse('$baseUrl/app/tour-plans'),
      headers: await _getHeaders(),
      body: jsonEncode(bodyData),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Failed to save tour plan: ${response.body}');
    }
  }

  Future<void> duplicatePlan(
    DateTime source,
    DateTime target,
    String action,
  ) async {
    await http.post(
      Uri.parse('$baseUrl/app/tour-plans/duplicate'),
      headers: await _getHeaders(),
      body: jsonEncode({
        'source_date': DateFormat('yyyy-MM-dd').format(source),
        'target_date': DateFormat('yyyy-MM-dd').format(target),
        'action': action,
      }),
    );
  }

  Future<void> deletePlan(DateTime date) async {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    await http.delete(
      Uri.parse('$baseUrl/app/tour-plans/$dateStr'),
      headers: await _getHeaders(),
    );
  }

  Future<void> submitNfwReport(
    DateTime date,
    String activity,
    String location,
    String remarks, {
    dynamic areaId,
    String? areaName,
  }) async {
    final url = Uri.parse('$baseUrl/app/nfw-submit');
    final String resolvedAreaName = (areaName != null && areaName.isNotEmpty)
        ? areaName
        : location;
    final dynamic parsedAreaId = areaId != null
        ? (int.tryParse(areaId.toString()) ?? areaId)
        : null;

    final Map<String, dynamic> body = {
      'report_date': DateFormat('yyyy-MM-dd').format(date),
      'activity': activity,
      if (parsedAreaId != null) ...{
        'area_id': parsedAreaId,
        'area_name': resolvedAreaName,
      } else ...{
        'location': resolvedAreaName,
      },
      'remarks': remarks,
    };

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${await getToken()}',
      },
      body: jsonEncode(body),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<List<dynamic>> getSubordinates({
    dynamic month,
    dynamic year,
    DateTime? date,
  }) async {
    final token = await getToken();

    String? monthStr;
    String? yearStr;

    if (date != null) {
      monthStr = date.month.toString();
      yearStr = date.year.toString();
    } else if (month is DateTime) {
      monthStr = month.month.toString();
      yearStr = (year != null) ? year.toString() : month.year.toString();
    } else {
      if (month != null) {
        monthStr = month.toString();
      }
      if (year != null) {
        yearStr = year.toString();
      }
    }

    String url = '$baseUrl/app/manager/subordinates';
    final queryParams = <String, String>{};
    if (monthStr != null && monthStr.isNotEmpty) {
      queryParams['month'] = monthStr;
    }
    if (yearStr != null && yearStr.isNotEmpty) {
      queryParams['year'] = yearStr;
    }

    if (queryParams.isNotEmpty) {
      final uri = Uri.parse(url).replace(queryParameters: queryParams);
      url = uri.toString();
    }

    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final rawData = decoded is Map ? decoded['data'] : decoded;
      if (rawData is List) return rawData;
      return [];
    }
    return [];
  }

  Uri getMclDoctorCsvExportUri(String employeeCode) {
    return Uri.parse('$baseUrl/export-mcl-dr-list')
        .replace(queryParameters: {'employee_code': employeeCode});
  }

  Future<List<Map<String, String>>> getSubordinatesUpload({
    dynamic month,
    dynamic year,
    DateTime? date,
  }) async {
    final token = await getToken();

    String? monthStr;
    String? yearStr;

    if (date != null) {
      monthStr = date.month.toString();
      yearStr = date.year.toString();
    } else if (month is DateTime) {
      monthStr = month.month.toString();
      yearStr = (year != null) ? year.toString() : month.year.toString();
    } else {
      if (month != null) {
        monthStr = month.toString();
      }
      if (year != null) {
        yearStr = year.toString();
      }
    }

    String url = '$baseUrl/app/manager/subordinates';
    final queryParams = <String, String>{};
    if (monthStr != null && monthStr.isNotEmpty) {
      queryParams['month'] = monthStr;
    }
    if (yearStr != null && yearStr.isNotEmpty) {
      queryParams['year'] = yearStr;
    }

    if (queryParams.isNotEmpty) {
      final uri = Uri.parse(url).replace(queryParameters: queryParams);
      url = uri.toString();
    }

    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      // Decode the response
      final decoded = jsonDecode(response.body);
      final List<dynamic> data = decoded['data'] ?? [];

      // Map the dynamic list to a strongly typed List<Map<String, String>>
      return List<Map<String, String>>.from(
        data.map(
          (item) => {
            'id': item['id'].toString(),
            'name': item['name'].toString(),
          },
        ),
      );
    } else {
      throw Exception('Failed to load subordinates');
    }
  }

  Future<List<Doctor>> getDoctorsForUser(int userId) async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/manager/doctors/$userId'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body)['data'];
      return data.map((e) => Doctor.fromJson(e)).toList();
    }
    return [];
  }

  Future<List<dynamic>> getNfwHistory() async {
    final token = await getToken(); // your logic to get token
    final response = await http.get(
      Uri.parse(
        '$baseUrl/app/nfw-history',
      ), // or /nfw-history depending on backend
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      return json['data']; // Assuming backend returns { "data": [...] }
    } else {
      throw Exception("Failed to load history");
    }
  }
  // --- LEAVE MANAGEMENT ---

  // 1. Get Leave Types & Balances (For Apply Screen)
  Future<Map<String, dynamic>> getLeaveMeta() async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/leave/meta'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load leave types');
    }
  }

  // 2. Apply for Leave
  Future<void> applyLeave(Map<String, dynamic> data) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/leave/apply'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
      body: jsonEncode(data),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      final error = jsonDecode(response.body);
      throw Exception(error['message'] ?? 'Failed to submit leave');
    }
  }

  // --- DCR UNLOCK REQUEST ---
  Future<Map<String, dynamic>> requestDcrUnlock({
    required String requestType,
    required int employeeId,
    required String reason,
    String? fromDate,
    String? toDate,
  }) async {
    final token = await getToken();

    final fields = <String, String>{
      'request_type': requestType,
      'employee_id': employeeId.toString(),
      'reason': reason,
    };
    if (fromDate != null &&
        fromDate.trim().isNotEmpty &&
        toDate != null &&
        toDate.trim().isNotEmpty) {
      fields['from_date'] = fromDate.trim();
      fields['to_date'] = toDate.trim();
    }

    final uri = Uri.parse('$baseUrl/dcr/unlock');
    final response = await http.post(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded',
    }, body: fields);

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw Exception('Failed to submit DCR unlock (${response.statusCode})');
    }
    throw Exception('Unexpected response from DCR unlock API');
  }

  // --- DCR STATUS ---
  Future<Map<String, dynamic>> fetchDcrStatus({required int employeeId}) async {
    final token = await getToken();
    final uri = Uri.parse(
        '$baseUrl/dcr/status?employee_id=$employeeId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw Exception('Unexpected response from DCR status API');
  }
  Future<Map<String, dynamic>> fetchDcrRequestsEnriched({required int employeeId}) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/dcr/requests?employee_id=$employeeId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    // If the server returns a List (legacy), wrap it so callers have a consistent shape
    if (decoded is List) {
      final first = decoded.isNotEmpty && decoded[0] is Map<String, dynamic>
          ? decoded[0] as Map<String, dynamic>
          : <String, dynamic>{};
      return first;
    }
    return <String, dynamic>{};
  }

  // Original list-only helper kept intact so nothing else breaks.
  Future<List<Map<String, dynamic>>> fetchDcrRequests({required int employeeId}) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/approvals/dcr-requests?employee_id=$employeeId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      final data = decoded['data'];
      if (data is Map<String, dynamic>) {
        final raw = data['requests'];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    }
    return <Map<String, dynamic>>[];
  }

  /// 1. GET /api/dcr/summary?employee_id={employeeId}
  Future<Map<String, dynamic>> fetchDcrSummary({required int employeeId}) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/dcr/summary?employee_id=$employeeId');
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to load dashboard summary (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return <String, dynamic>{};
  }

  /// 2. GET /api/dcr/requests/by-category
  Future<Map<String, dynamic>> fetchDcrRequestsByCategory({
    required int employeeId,
    required String category,
    int page = 1,
    int perPage = 20,
  }) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/dcr/requests/by-category').replace(
      queryParameters: {
        'employee_id': employeeId.toString(),
        'category': category,
        'page': page.toString(),
        'per_page': perPage.toString(),
      },
    );
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to load $category approvals (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    final data = (decoded is Map && decoded['data'] is Map)
        ? Map<String, dynamic>.from(decoded['data'] as Map)
        : (decoded is Map
            ? Map<String, dynamic>.from(decoded)
            : <String, dynamic>{});

    final rawRequests = data['requests'];
    final requests = (rawRequests is List)
        ? rawRequests
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final pagination = data['pagination'] is Map
        ? Map<String, dynamic>.from(data['pagination'] as Map)
        : <String, dynamic>{
            'current_page': page,
            'per_page': perPage,
            'total': requests.length,
            'last_page': page,
          };

    return {
      'category': data['category']?.toString() ?? category,
      'requests': requests,
      'pagination': pagination,
    };
  }

  /// 3a. GET /api/notifications/unread-count
  Future<int> fetchUnreadNotificationCount() async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/notifications/unread-count');
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to fetch unread count (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is Map) {
      final data = decoded['data'];
      final rawCount = (data is Map ? data['unread_notification_count'] : null) ??
          decoded['unread_notification_count'];
      return int.tryParse(rawCount?.toString() ?? '') ?? 0;
    }
    return 0;
  }

  /// 3b. GET /api/notifications?page={page}
  Future<Map<String, dynamic>> fetchNotifications({int page = 1}) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/notifications').replace(
      queryParameters: {'page': page.toString()},
    );
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to load notifications (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      return {
        'notifications': <Map<String, dynamic>>[],
        'current_page': page,
        'last_page': page,
        'unread_notification_count': null,
      };
    }

    final root = Map<String, dynamic>.from(decoded);
    final dynamic rawData = root['data'];
    List<dynamic> rawList = const [];
    Map<String, dynamic> paginationSource = root;

    if (rawData is List) {
      rawList = rawData;
      if (root['meta'] is Map) {
        paginationSource = Map<String, dynamic>.from(root['meta'] as Map);
      } else if (root['pagination'] is Map) {
        paginationSource = Map<String, dynamic>.from(root['pagination'] as Map);
      }
    } else if (rawData is Map) {
      final dataMap = Map<String, dynamic>.from(rawData);
      if (dataMap['notifications'] is List) {
        rawList = dataMap['notifications'] as List;
      } else if (dataMap['data'] is List) {
        rawList = dataMap['data'] as List;
      } else if (dataMap['items'] is List) {
        rawList = dataMap['items'] as List;
      }

      if (dataMap['pagination'] is Map) {
        paginationSource = Map<String, dynamic>.from(dataMap['pagination'] as Map);
      } else if (dataMap['meta'] is Map) {
        paginationSource = Map<String, dynamic>.from(dataMap['meta'] as Map);
      } else {
        paginationSource = dataMap;
      }
    } else if (root['notifications'] is List) {
      rawList = root['notifications'] as List;
    }

    final notifications = rawList
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final int currentPage =
        int.tryParse(paginationSource['current_page']?.toString() ?? '') ?? page;
    final int lastPage =
        int.tryParse(paginationSource['last_page']?.toString() ?? '') ?? currentPage;
    final dynamic rawUnread =
        (rawData is Map ? rawData['unread_notification_count'] : null) ??
            root['unread_notification_count'];
    final int? unreadCount =
        rawUnread != null ? int.tryParse(rawUnread.toString()) : null;

    return {
      'notifications': notifications,
      'current_page': currentPage,
      'last_page': lastPage,
      'unread_notification_count': unreadCount,
    };
  }

  /// 3c. POST /api/notifications/{recipientId}/read
  Future<Map<String, dynamic>> markNotificationRead(int recipientId) async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/notifications/$recipientId/read');
    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to mark notification read (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    return decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
  }

  /// 3d. POST /api/notifications/read-all
  Future<Map<String, dynamic>> markAllNotificationsRead() async {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/notifications/read-all');
    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to mark all notifications read (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    return decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
  }

  // 3. Get Leave History List
  Future<List<dynamic>> getLeaves() async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/leaves'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      return json['data'];
    } else {
      throw Exception('Failed to load leave history');
    }
  }

  // 4. Get Single Leave Details
  Future<Map<String, dynamic>> getLeaveDetails(int id) async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/leaves/$id'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load details');
    }
  }

  Future<List<dynamic>> getJointWorkRequests() async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/manager/joint-requests'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      return json['data'] ?? [];
    } else {
      throw Exception('Failed to load requests');
    }
  }

  // 2. Approve Request (Create Manager Report)
  Future<void> approveJointWork(String reportId, String remark) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/manager/approve-joint'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
      body: jsonEncode({'report_id': reportId, 'remark': remark}),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      final error = jsonDecode(response.body);
      throw Exception(error['message'] ?? 'Failed to approve');
    }
  }
// Fetch calculation
Future<Map<String, dynamic>> calculateExpense(String dateStr) async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/calculate?date=$dateStr'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else if (response.statusCode == 404) {
        throw "No DCR found for this date.";
      } else {
        throw "Server Error: ${response.statusCode}";
      }
    } catch (e) {
      // Re-throw the error to be caught by the UI
      rethrow;
    }
  }

  // Submit Expense with Image
  // Submit Expense with Image (WEB SAFE)
  Future<void> submitExpense(
    Map<String, String> payload,
    List<PlatformFile> attachments, { // CHANGED: from List<File> to List<PlatformFile>
    List<Map<String, dynamic>> otherItems = const [],
  }) async {
    final token = await getToken();
    var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/app/expense/submit'));
    
    request.headers.addAll({
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
    
    request.fields.addAll(payload);
    
    // CHANGED: Use fromBytes for Web compatibility with path fallback on mobile
    for (final file in attachments) {
      List<int>? bytes = file.bytes;
      if (bytes == null && !kIsWeb && file.path != null && file.path!.isNotEmpty) {
        try {
          final ioFile = io.File(file.path!);
          if (ioFile.existsSync()) {
            bytes = ioFile.readAsBytesSync();
          }
        } catch (_) {}
      }
      if (bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'attachments[]', 
            bytes, 
            filename: file.name,
          ),
        );
      }
    }
    
    // Itemized other expenses (Toll, Courier, Parking, Food Bill, etc.)
    for (var i = 0; i < otherItems.length; i++) {
      final item = otherItems[i];
      request.fields['other_items[$i][type]'] = item['type']?.toString() ?? 'Other';
      request.fields['other_items[$i][amount]'] = item['amount']?.toString() ?? '0';
      
      final billPath = item['bill_path']?.toString();
      if (billPath != null && billPath.isNotEmpty) {
        request.fields['other_items[$i][bill_path]'] = billPath;
      }
      
      // Ensure the UI passes a PlatformFile here instead of dart:io File
      final bill = item['bill'] as PlatformFile?; 
      if (bill != null) {
        List<int>? billBytes = bill.bytes;
        if (billBytes == null && !kIsWeb && bill.path != null && bill.path!.isNotEmpty) {
          try {
            final ioFile = io.File(bill.path!);
            if (ioFile.existsSync()) {
              billBytes = ioFile.readAsBytesSync();
            }
          } catch (_) {}
        }
        if (billBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'other_bills[$i]', 
              billBytes, 
              filename: bill.name,
            ),
          );
        }
      }
    }
    
    var streamedResponse = await request.send();
    var response = await http.Response.fromStream(streamedResponse);
    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to submit expense');
    }
  }

  Future<Map<String, dynamic>> getSubordinateMonthlyExpenses(int userId, int month, int year) async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/subordinate-summary?user_id=$userId&month=$month&year=$year'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception('Failed to load subordinate expenses');
  }

  Future<List<Map<String, dynamic>>> getSubordinateDailyExpenses(int userId, int month, int year) async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/subordinate-daily?user_id=$userId&month=$month&year=$year'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return List<Map<String, dynamic>>.from(body['data'] ?? []);
    }
    throw Exception('Failed to load subordinate daily expenses');
  }
  Future<void> approveSubordinateExpense(int userId, int month, int year) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/approve-month'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'user_id': userId, 'month': month, 'year': year}),
    );
    if (response.statusCode != 200) throw Exception(json.decode(response.body)['message'] ?? 'Failed to approve');
  }

  Future<void> rejectSubordinateExpense(int userId, int month, int year, String reason) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/reject-month'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'user_id': userId, 'month': month, 'year': year, 'reason': reason}),
    );
    if (response.statusCode != 200) throw Exception(json.decode(response.body)['message'] ?? 'Failed to reject');
  }

  Future<Map<String, dynamic>> getBrandsWithMeta({int? userId}) async {
    final token = await getToken();
    final uri = userId != null
        ? Uri.parse('$baseUrl/app/brands?user_id=$userId')
        : Uri.parse('$baseUrl/app/brands');
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final rawList = decoded is Map ? (decoded['data'] ?? const []) : decoded;
      final brands = rawList is List
          ? rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];

      String? capRule;
      if (decoded is Map && decoded['doctor_cap_rule'] != null) {
        final s = decoded['doctor_cap_rule'].toString().trim();
        if (s.isNotEmpty && s.toLowerCase() != 'null') capRule = s;
      }
      if (capRule == null) {
        for (final b in brands) {
          final raw = b['doctor_cap_rule']?.toString().trim();
          if (raw != null && raw.isNotEmpty && raw.toLowerCase() != 'null') {
            capRule = raw;
            break;
          }
        }
      }
      return {
        'brands': brands,
        'doctor_cap_rule': capRule,
      };
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  Future<List<Map<String, dynamic>>> getBrands({int? userId}) async {
    final res = await getBrandsWithMeta(userId: userId);
    return List<Map<String, dynamic>>.from(res['brands'] ?? const []);
  }

  Future<Map<String, dynamic>> getBrandDoctors(int brandId, {int? userId}) async {
    final token = await getToken();
    final uri = userId != null
        ? Uri.parse('$baseUrl/app/brands/$brandId/doctors?user_id=$userId')
        : Uri.parse('$baseUrl/app/brands/$brandId/doctors');
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception(_errorMessageFromBody(response.body));
  }

  Future<void> addDoctorsToBrand(int brandId, List<int> doctorIds) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/brands/$brandId/doctors'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'doctor_ids': doctorIds}),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> removeDoctorFromBrand(int brandId, int doctorId) async {
    final token = await getToken();
    final response = await http.delete(
      Uri.parse('$baseUrl/app/brands/$brandId/doctors/$doctorId'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> submitBrandsForApproval() async {
    final token = await getToken();
    final user = await getUser();
    final response = await http.post(
      Uri.parse('$baseUrl/app/brands/submit'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      // Backend receives the logged-in user's id explicitly, matching the brand list fetch.
      body: jsonEncode({'user_id': user?.employeeId}),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> approveBrandList(int userId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/brands/$userId/approve'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  Future<void> rejectBrandList(int userId, String reason) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/brands/$userId/reject'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'reason': reason}),
    );
    if (response.statusCode != 200) {
      throw Exception(_errorMessageFromBody(response.body));
    }
  }

  /// Checks whether Brand Pathfinder PDF export is available for the current user or subordinate.
  Future<PathfinderPdfStatus?> getPathfinderPdfStatus({int? userId}) async {
    try {
      final base = Uri.parse('$baseUrl/app/brands/pathfinder-pdf-status');
      final uri = userId != null
          ? base.replace(queryParameters: {'user_id': userId.toString()})
          : base;
      final response = await http.get(uri, headers: await _getHeaders());
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic> &&
            body['error'] != true &&
            (body['status'] == true || body['data'] is Map) &&
            body['data'] is Map) {
          return PathfinderPdfStatus.fromJson(body);
        }
      }
    } catch (e) {
      debugPrint('Error fetching Pathfinder PDF status: $e');
    }
    return null;
  }

  Uri buildPathfinderPdfExportUri({
    required String? pathfinderPdfUrl,
    int? brandId,
    String? search,
    String? speciality,
    String? approvalStatus,
    int? userId,
    bool download = true,
  }) {
    final resolvedUri = _resolvePdfBaseUri(pathfinderPdfUrl);
    final params = Map<String, String>.from(resolvedUri.queryParameters);

    void putIfActive(String key, String? value, {bool skipAll = false}) {
      final trimmed = value?.trim();
      final isSkippedAll = skipAll && trimmed?.toLowerCase() == 'all';
      if (trimmed != null && trimmed.isNotEmpty && !isSkippedAll) {
        params[key] = trimmed;
      } else {
        params.remove(key);
      }
    }

    if (brandId != null && brandId > 0) {
      params['brand_id'] = brandId.toString();
    } else {
      params.remove('brand_id');
    }
    putIfActive('search', search);
    putIfActive('speciality', speciality, skipAll: true);
    putIfActive('approval_status', approvalStatus, skipAll: true);
    if (userId != null) {
      params['user_id'] = userId.toString();
    } else {
      params.remove('user_id');
    }
    params['download'] = download ? '1' : '0';

    return resolvedUri.replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<Map<String, dynamic>> getMyDoctorListResponse({
    int? brandId,
    bool availableOnly = false,
  }) async {
    final token = await getToken();
    final queryParams = <String, String>{};
    if (brandId != null) queryParams['brand_id'] = brandId.toString();
    if (availableOnly) queryParams['available_only'] = '1';

    var uri = Uri.parse('$baseUrl/app/doctors/my-list');
    if (queryParams.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParams);
    }

    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      if (decoded is List) {
        return {'data': decoded};
      }
      return {'data': const []};
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  Future<List<Map<String, dynamic>>> getMyDoctorList({
    int? brandId,
    bool availableOnly = false,
  }) async {
    final res = await getMyDoctorListResponse(
      brandId: brandId,
      availableOnly: availableOnly,
    );
    final raw = res['data'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  // ── Dr-Brand-Map API methods (Zorberry)
  Future<List<Map<String, dynamic>>> getDrBrandMapBrands({int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/app/dr-brand-map/brands?user_id=$userId'
        : '$baseUrl/app/dr-brand-map/brands';
    final response = await http.get(Uri.parse(url),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'});
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return List<Map<String, dynamic>>.from(body['data'] ?? []);
    }
    throw Exception('Failed to load Dr-Brand-Map brands');
  }


  Future<List<Map<String, dynamic>>> getDrBrandMapSummary({int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/app/dr-brand-map/brands/doctor-summary?user_id=$userId'
        : '$baseUrl/app/dr-brand-map/brands/doctor-summary';
    try {
      final response = await http.get(Uri.parse(url),
          headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'});
      final body = json.decode(response.body);
      if (response.statusCode == 200) {
        final raw = body['data'] ?? body;
        if (raw is List) return List<Map<String, dynamic>>.from(raw);
        return [];
      }
      return [
        {
          '__error__': true,
          'status': response.statusCode,
          'message': body['message']?.toString() ?? 'Failed to load summary',
        }
      ];
    } catch (_) {
      return [{'__error__': true, 'status': 0, 'message': 'Network error. Please try again.'}];
    }
  }

  /// GET /app/dr-brand-map/brands/{id}/doctors
  Future<Map<String, dynamic>> getDrBrandMapDoctors(int brandId, {int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/app/dr-brand-map/brands/$brandId/doctors?user_id=$userId'
        : '$baseUrl/app/dr-brand-map/brands/$brandId/doctors';
    final response = await http.get(Uri.parse(url),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'});
    if (response.statusCode == 200) return Map<String, dynamic>.from(json.decode(response.body));
    throw Exception('Failed to load doctors for brand');
  }

  /// POST /app/dr-brand-map/brands/{id}/doctors
  Future<void> addDrBrandMapDoctors(int brandId, List<int> doctorIds) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/$brandId/doctors'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: json.encode({'doctor_ids': doctorIds}),
    );
    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to add doctors');
    }
  }

  /// DELETE /app/dr-brand-map/brands/{id}/doctors/{doctorId}
  Future<String> removeDrBrandMapDoctor(int brandId, int doctorId) async {
    final token = await getToken();
    final response = await http.delete(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/$brandId/doctors/$doctorId'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    final body = json.decode(response.body);
    if (response.statusCode == 200) {
      return body['message']?.toString() ?? 'Doctor removed from brand successfully';
    } else {
      throw Exception(body['message'] ?? 'Failed to remove doctor');
    }
  }

  /// POST /app/dr-brand-map/brands/submit
  Future<void> submitDrBrandMapApproval(int brandId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/submit'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: json.encode({'brand_id': brandId}),
    );
    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to submit');
    }
  }

  /// POST /app/dr-brand-map/brands/{userId}/approve
  Future<void> approveDrBrandMap(int userId, int brandId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/$userId/approve'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: json.encode({'brand_id': brandId}),
    );
    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to approve');
    }
  }

  /// POST /app/dr-brand-map/brands/{userId}/reject
  Future<void> rejectDrBrandMap(int userId, int brandId, String reason) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/$userId/reject'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: json.encode({'brand_id': brandId, 'reject_reason': reason}),
    );
    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to reject');
    }
  }

  /// GET /app/dr-brand-map/doctors/my-list?employee_id={id}
  Future<List<Map<String, dynamic>>> getDrBrandMapDoctorList({int? brandId}) async {
    final token = await getToken();
    final user = await getUser();
    
    final queryParams = <String>[];
    if (user?.employeeId != null) queryParams.add('employee_id=${user!.employeeId}');
    if (brandId != null) queryParams.add('brand_id=$brandId');
    
    final queryString = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';
    final url = '$baseUrl/app/dr-brand-map/doctors/my-list$queryString';
    
    try {
      final response = await http.get(Uri.parse(url),
          headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'});
      final body = json.decode(response.body);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(body['data'] ?? []);
      }
      return [
        {
          '__error__': true,
          'status': response.statusCode,
          'message': body['message']?.toString() ?? 'Failed to load doctor list',
        }
      ];
    } catch (_) {
      return [{'__error__': true, 'status': 0, 'message': 'Network error. Please try again.'}];
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SOBIXO SPECIAL 3 CAMPAIGN API METHODS (Exact backend endpoints) ───────
  // ═══════════════════════════════════════════════════════════════════════════

  /// 2. GET /api/sobixo-brand-map/brands
  Future<List<Map<String, dynamic>>> getSobixoBrands({int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/sobixo-brand-map/brands?user_id=$userId'
        : '$baseUrl/sobixo-brand-map/brands';
    final response = await http.get(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return List<Map<String, dynamic>>.from(body['data'] ?? []);
    }
    throw Exception('Failed to load Sobixo brand details');
  }

  /// 3. GET /api/sobixo-brand-map/doctors/my-list (Strictly Brand Pathfinder approved)
  Future<List<Map<String, dynamic>>> getSobixoDoctorList() async {
    final token = await getToken();
    final url = '$baseUrl/sobixo-brand-map/doctors/my-list';
    final response = await http.get(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    final body = json.decode(response.body);
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(body['data'] ?? []);
    }
    return [
      {
        '__error__': true,
        'status': response.statusCode,
        'message': body['message']?.toString() ?? 'Failed to load Sobixo doctor list',
      }
    ];
  }

  /// 4. GET /api/sobixo-brand-map/brands/{brand_id}/doctors
  Future<Map<String, dynamic>> getSobixoDoctors(int brandId, {int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/sobixo-brand-map/brands/$brandId/doctors?user_id=$userId'
        : '$baseUrl/sobixo-brand-map/brands/$brandId/doctors';
    final response = await http.get(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body));
    }
    throw Exception('Failed to load selected doctors for Sobixo');
  }

  /// 5. POST /api/sobixo-brand-map/brands/{brand_id}/verify-doctors
  Future<Map<String, dynamic>> verifyAndSubmitSobixoDoctors(
    int brandId, {
    required List<int> doctorIds,
    required List<Map<String, dynamic>> verifiedDetails,
    bool submitFinal = true,
  }) async {
    final token = await getToken();
    final url = '$baseUrl/sobixo-brand-map/brands/$brandId/verify-doctors';
    final body = json.encode({
      'brand_id': brandId,
      'submit_final': submitFinal,
      'doctor_ids': doctorIds,
      'verified_details': verifiedDetails,
    });
    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: body,
    );
    final decoded = json.decode(response.body);
    if (response.statusCode == 200 || response.statusCode == 201) {
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {'status': 200, 'message': 'Verified and submitted successfully'};
    } else {
      final msg = decoded is Map
          ? (decoded['message'] ?? decoded['error'] ?? 'Verification failed')
          : 'Verification failed';
      throw Exception(msg.toString());
    }
  }

  /// 6. DELETE /api/sobixo-brand-map/brands/{brand_id}/doctors/{doctor_id}
  Future<String> removeSobixoDoctor(int brandId, int doctorId) async {
    final token = await getToken();
    final url = '$baseUrl/sobixo-brand-map/brands/$brandId/doctors/$doctorId';
    final response = await http.delete(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    final body = json.decode(response.body);
    if (response.statusCode == 200) {
      return body['message']?.toString() ?? 'Doctor removed from SOBIXO successfully';
    } else {
      throw Exception(body['message'] ?? 'Failed to remove doctor from SOBIXO');
    }
  }

  Future<List<Map<String, dynamic>>> getSobixoDoctorSummary({int? userId}) async {
    final token = await getToken();
    final url = userId != null
        ? '$baseUrl/sobixo-brand-map/brands/doctor-summary?user_id=$userId'
        : '$baseUrl/sobixo-brand-map/brands/doctor-summary';
    final response = await http.get(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    final body = json.decode(response.body);
    if (response.statusCode == 200) {
      final raw = body['data'] ?? body;
      if (raw is List) return List<Map<String, dynamic>>.from(raw);
      return [];
    }
    return [
      {
        '__error__': true,
        'status': response.statusCode,
        'message': body['message']?.toString() ?? 'Failed to load Sobixo doctor summary',
      }
    ];
  }

  /// 8. POST /api/sobixo-brand-map/brands/{subordinate_user_id}/approve
  Future<void> approveSobixoBrand(int subordinateUserId, int brandId) async {
    final token = await getToken();
    final url = '$baseUrl/sobixo-brand-map/brands/$subordinateUserId/approve';
    final body = json.encode({'brand_id': brandId});
    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: body,
    );
    if (response.statusCode != 200) {
      final decoded = json.decode(response.body);
      throw Exception(decoded['message'] ?? 'Failed to approve Sobixo brand');
    }
  }

  /// 9. POST /api/sobixo-brand-map/brands/{subordinate_user_id}/reject
  Future<void> rejectSobixoBrand(int subordinateUserId, int brandId, String rejectReason) async {
    final token = await getToken();
    final url = '$baseUrl/sobixo-brand-map/brands/$subordinateUserId/reject';
    final body = json.encode({
      'brand_id': brandId,
      'reject_reason': rejectReason,
    });
    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: body,
    );
    if (response.statusCode != 200) {
      final decoded = json.decode(response.body);
      throw Exception(decoded['message'] ?? 'Failed to reject Sobixo brand');
    }
  }

  /// POST /app/dr-brand-map/brands/{brandId}/weekly-rxn
  Future<void> submitDrBrandMapWeeklyRxn(int brandId, Map<String, dynamic> payload) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/dr-brand-map/brands/$brandId/weekly-rxn'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: json.encode(payload),
    );

    dynamic body;
    try {
      body = json.decode(response.body);
    } catch (_) {}

    final bool isHttpError = response.statusCode != 200 && response.statusCode != 201;
    final bool isBodyError = body is Map &&
        (body['error'] == true ||
         body['status'] == false ||
         body['status'] == 500 ||
         body['status'] == 400 ||
         body['status'] == 422 ||
         (body['status'] is int && (body['status'] as int) >= 400));

    if (isHttpError || isBodyError) {
      String errorMsg = '';
      if (body is Map) {
        final msg = body['message']?.toString();
        if (msg != null && msg.trim().isNotEmpty) {
          errorMsg = msg.trim();
        } else if (body['error'] != null && body['error'] != true && body['error'] != false) {
          errorMsg = body['error'].toString().trim();
        } else if (body['errors'] != null) {
          errorMsg = body['errors'].toString().trim();
        }
      }
      if (errorMsg.isEmpty) {
        final statusCode = (body is Map && body['status'] is int) ? body['status'] : response.statusCode;
        errorMsg = 'Server error ($statusCode)';
      }
      throw Exception(errorMsg);
    }
  }


  Future<Map<String, dynamic>> getDrBrandMapWeeklyRxn(
    int brandId, {
    String? startDate,
    String? endDate,
    String? weekStart,
    String? weekEnd,
    int? weekNumber,
    int? userId,
  }) async {
    final token = await getToken();
    try {
      final queryParams = <String, String>{};
      final ws = weekStart ?? startDate;
      final we = weekEnd ?? endDate;
      if (ws != null && ws.isNotEmpty) {
        queryParams['week_start'] = ws;
      }
      if (we != null && we.isNotEmpty) {
        queryParams['week_end'] = we;
      }
      if (weekNumber != null && weekNumber > 0) {
        queryParams['week_number'] = weekNumber.toString();
      }
      if (userId != null && userId > 0) {
        queryParams['user_id'] = userId.toString();
      }

      final uri = Uri.parse('$baseUrl/app/dr-brand-map/brands/$brandId/weekly-rxn').replace(
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return {};
    } catch (_) {
      return {};
    }
  }

// Submit all expenses for the month
  Future<void> submitMonthlyExpense(int month, int year) async {
         final token = await getToken();

    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/submit-month'),
      headers: {
        'Authorization': 'Bearer $token', 
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'month': month,
        'year': year,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(json.decode(response.body)['message'] ?? 'Failed to submit monthly expense');
    }
  }
  Future<Map<String, dynamic>> getMonthlySummary(int month, int year) async {
    var token = await getToken();
  final response = await http.get(
    Uri.parse('$baseUrl/app/expense/monthly-summary?month=$month&year=$year'),
    headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
  );
  if (response.statusCode == 200) return json.decode(response.body);
  throw Exception("Failed to load summary");
}

Future<void> submitFullMonth(int month, int year) async {
    var token = await getToken();
  final response = await http.post(
    Uri.parse('$baseUrl/app/expense/submit-month'),
    headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    body: {'month': month.toString(), 'year': year.toString()},
  );
  if (response.statusCode != 200) throw Exception("Final submission failed");
}

  Future<Map<String, dynamic>> getMonthlyExpenses(DateTime date) async {
    final token = await getToken();
    final monthStr = DateFormat('yyyy-MM').format(date); // Send '2026-02'

    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/monthly?month=$monthStr'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception("Failed to load summary");
    }
  }

  // ─── Routes ─────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getRoutes() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/routes'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final list = body is List ? body : (body['data'] ?? []);
        return List<Map<String, dynamic>>.from(list);
      }
    } catch (_) {}
    return [];
  }

  // ─── Expense Rates (all DA rates by designation) ─────────────────────────────

  Future<Map<String, dynamic>> getAllExpenseRates() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/all-rates'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
    } catch (_) {}
    return {};
  }

  Future<Map<String, dynamic>> getCalendarStatus(int month, int year) async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/calendar-status?month=$month&year=$year'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
    } catch (_) {}
    return {};
  }

  Future<List<Map<String, dynamic>>> getGstBills(int month, int year, {int? employeeId}) async {
    try {
      final token = await getToken();
      var url = '$baseUrl/app/expense/gst-bills?month=$month&year=$year';
      if (employeeId != null) url += '&employee_id=$employeeId';
      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        return List<Map<String, dynamic>>.from(body['data'] ?? body);
      }
    } catch (_) {}
    return [];
  }

  // ─── Expense TA Routes (expense_rates_ta) ───────────────────────────────────

  Future<Map<String, dynamic>> getTransitFromLocation(String date) async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/transit-from?date=${Uri.encodeComponent(date)}'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
    } catch (_) {}
    return {'from_town': '', 'is_hq': true};
  }

  /// Returns {routes, hq_location, has_own_policy, subordinate_locations, ...}
  /// has_own_policy: true when the employee has their own entries in expense_rates_ta.
  /// subordinate_locations: flat list of unique town codes from all subordinates (for manager dropdowns).
  Future<Map<String, dynamic>> getTaRoutes() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/ta-routes?include_subordinates=1'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final list = body['data'] ?? body;
        // Determine HQ from is_hq flag logic:
          // 1. Collect all routes where is_hq == 1 (can be multiple)
          // 2. Among those, find the one where from_town_code matches hq
          // 3. That entry's from_town_code is the real HQ of this user
          // Note: body['hq_location'] is now always "" — kept below as comment only
          String? resolvedHq;
          if (list is List) {
            final isHqRows = list.where(
              (r) => r is Map && (r['is_hq'] == 1 || r['is_hq'] == '1')
            ).toList();
            for (final row in isHqRows) {
              final fromTown = row['from_town_code']?.toString().trim().toUpperCase() ?? '';
              final hq       = row['hq']?.toString().trim().toUpperCase() ?? '';
              if (fromTown.isNotEmpty && hq.isNotEmpty && fromTown == hq) {
                resolvedHq = row['from_town_code']?.toString().trim();
                break;
              }
            }
            // Fallback: if no exact match found, take first is_hq=1 row's hq field
            if (resolvedHq == null && isHqRows.isNotEmpty) {
              resolvedHq = isHqRows.first['hq']?.toString().trim();
            }
          }
          // Final fallback to empty (body['hq_location'] is now always "")
          // resolvedHq will be null if backend sends no is_hq=1 row at all

          return {
          'routes': List<Map<String, dynamic>>.from(list is List ? list : [])
              ..removeWhere((r) => r['is_hq'] == 1 || r['is_hq'] == '1'),
          // 'hq_location': body['hq_location'],  
          'hq_location': resolvedHq,  
          'has_own_policy':        body['has_own_policy'] == true || body['has_own_policy'] == 1,
          'subordinate_locations': List<String>.from(body['subordinate_locations'] ?? []),
          'allow_da_selection':    body['allow_da_selection'],
          'da_hq':    body['da_hq'],
          'da_ex_hq': body['da_ex_hq'],
          'da_ex':    body['da_ex'],
          'da_os':    body['da_os'],
          'da_ex_os': body['da_ex_os'],
        };
      }
    } catch (_) {}
    return {
      'routes': <Map<String, dynamic>>[],
      'hq_location': null,
      'has_own_policy': true,
      'subordinate_locations': <String>[],
    };
  }

  /// GET /app/expense/route-km-suggestion?from_town=X&to_town=Y
  /// Returns the minimum km found in expense_rates_ta for this pair across all
  /// other employees. Used to pre-fill the "Add Route" form with a suggestion.
  Future<Map<String, dynamic>> getRouteKmSuggestion({
    required String fromTown,
    required String toTown,
  }) async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse(
            '$baseUrl/app/expense/route-km-suggestion'
            '?from_town=${Uri.encodeComponent(fromTown)}'
            '&to_town=${Uri.encodeComponent(toTown)}'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) return json.decode(response.body);
    } catch (_) {}
    return {'found': false, 'suggested_km': null};
  }

  /// POST /app/expense/save-route
  /// Saves a new employee-specific route into expense_rates_ta.
  /// Backend deduplicates by (from_town_code, to_town_code, employee_code).
  Future<void> saveExpenseRoute({
    required String fromTown,
    required String toTown,
    required String modeOfTravel,
    required double kms,
    String? stationType,
  }) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/save-route'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: json.encode({
        'from_town_code': fromTown,
        'to_town_code': toTown,
        'mode_of_travel': modeOfTravel,
        'kms': kms.toStringAsFixed(1),
        'station_type': stationType,
      }),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          json.decode(response.body)['message'] ?? 'Failed to save route');
    }
  }

  // ─── NFW DA Rate (expense_rates by designation) ──────────────────────────────

  Future<Map<String, dynamic>> getNfwDaRate({String type = 'Meeting', String? location}) async {
    final token = await getToken();
    var query = 'type=${Uri.encodeComponent(type)}';
    if (location != null && location.isNotEmpty) {
      query += '&location=${Uri.encodeComponent(location)}';
    }
    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/nfw-rate?$query'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception(
        json.decode(response.body)['message'] ?? 'Failed to load NFW rate');
  }

  /// GET /app/expense/admin-work-types
  /// Returns active admin_work types with their allowance amounts.
  Future<List<Map<String, dynamic>>> getAdminWorkTypes() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/admin-work-types'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        return List<Map<String, dynamic>>.from(body['data'] ?? []);
      }
    } catch (_) {}
    return [];
  }

  /// GET /app/expense/da-config
  /// Returns {allow_da_selection: 0/1, da_hq: n, da_ex_hq: n, da_os: n, da_ex_os: n}
  Future<Map<String, dynamic>> getExpenseDaConfig() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/expense/da-config'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) return json.decode(response.body);
    } catch (_) {}
    return {'allow_da_selection': 0};
  }

  /// POST /app/expense/recalculate-location
  /// Sends explicit from_town + to_town so the server can compute
  /// TA (FIXED / train-slab / km×3.5) and DA (by station_type) for that route.
  /// Returns {da_type, da_amount, total_km, road_km, ta_amount, ta_mode, station_type, from_town, to_town}
  Future<Map<String, dynamic>> recalculateOnLastLocation(
      String date, String fromTown, String toTown,
      {String? nfwType, String? taDirection, List<String>? waypoints}) async {
    final token = await getToken();
    final body = <String, dynamic>{
      'date'      : date,
      'from_town' : fromTown,
      'to_town'   : toTown,
    };
    if (waypoints != null && waypoints.length >= 2) {
      body['waypoints'] = waypoints;
    }
    if (nfwType != null && nfwType.isNotEmpty) {
      body['nfw_type'] = nfwType.toLowerCase();
    }
    if (taDirection != null && taDirection.isNotEmpty) {
      body['ta_direction'] = taDirection;
    }
    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/recalculate-location'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception(
        json.decode(response.body)['message'] ?? 'Recalculation failed');
  }

  /// POST /app/expense/recalculate-location
  /// Multi-stop variant: sends all waypoints so the server processes each
  /// segment (A→B, B→C, …) separately and returns aggregated total_km + ta_amount.
  Future<Map<String, dynamic>> recalculateWithWaypoints(
      String date, List<String> waypoints,
      {String? taDirection}) async {
    final token = await getToken();
    final body = <String, dynamic>{
      'date'      : date,
      'from_town' : waypoints.first,
      'to_town'   : waypoints.last,
      'waypoints' : waypoints,
    };
    if (taDirection != null && taDirection.isNotEmpty) {
      body['ta_direction'] = taDirection;
    }
    final response = await http.post(
      Uri.parse('$baseUrl/app/expense/recalculate-location'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: json.encode(body),
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception(
        json.decode(response.body)['message'] ?? 'Recalculation failed');
  }

  // ─── Locations Master ────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getLocations() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/locations'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final list = body is List ? body : (body['data'] ?? []);
        return List<Map<String, dynamic>>.from(list);
      }
    } catch (_) {}
    return [];
  }

  // ─── New Doctor Master ──────────────────────────────────────────────────────

  Future<List<dynamic>> getNewDoctorMaster({int? userId}) async {
    final token = await getToken();
    final uri = userId != null
        ? Uri.parse('$baseUrl/app/new-doctor-master?user_id=$userId')
        : Uri.parse('$baseUrl/app/new-doctor-master');
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      final body = jsonDecode(response.body);
      return body is List ? body : (body['data'] ?? []);
    }
    return [];
  }

  Future<void> addNewDoctor(Map<String, dynamic> data) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/new-doctor-master'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(data),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to add doctor');
    }
  }

  Future<void> updateNewDoctor(int id, Map<String, dynamic> data) async {
    final token = await getToken();
    final response = await http.put(
      Uri.parse('$baseUrl/app/new-doctor-master/$id'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(data),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to update doctor');
    }
  }

  // ─── Doctor Speciality Targets ───────────────────────────────────────────────

  /// Returns {speciality: {required: int, three_visit_quota: int}}
  Future<Map<String, dynamic>> getDoctorSpecialityTargets() async {
    try {
      final token = await getToken();
      final response = await http.get(
        Uri.parse('$baseUrl/app/new-doctor-master/speciality-targets'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body));
      }
    } catch (_) {}
    return {};
  }

  Future<Map<String, List<String>>> getNewDoctorMasterOptions() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/app/new-doctor-master/options'),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final data = body is Map && body['data'] is Map ? body['data'] : body;
        List<String> readList(String key) {
          final raw = data[key];
          if (raw is List) {
            return raw
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
          return <String>[];
        }

        return {
          'specialty_qualifications': readList('specialty_qualifications'),
          'practice_types': readList('practice_types'),
        };
      }
    } catch (e) {
      debugPrint('Error fetching new doctor options: $e');
    }
    return {
      'specialty_qualifications': <String>[],
      'practice_types': <String>[],
    };
  }

  Future<List<String>> getPracticeTypesBySpeciality(String speciality) async {
    try {
      final encoded = Uri.encodeComponent(speciality);
      final response = await http.get(
        Uri.parse('$baseUrl/app/new-doctor-master/practice-types?speciality=$encoded'),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final raw = body['data'] ?? body;
        if (raw is List) {
          return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching practice types: $e');
    }
    return [];
  }

  Future<void> updateDoctorVisitCategory(int id, String category) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/new-doctor-master/$id/category'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'visit_category': category}),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to update category');
    }
  }

  Future<void> submitDoctorListForApproval() async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/new-doctor-master/submit-approval'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to submit for approval');
    }
  }

  Future<void> approveNewDoctorList(int userId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/new-doctor-master/$userId/approve'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to approve list');
    }
  }

  Future<void> rejectNewDoctorList(int userId, String reason) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/new-doctor-master/$userId/reject'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'reason': reason}),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to reject list');
    }
  }

  Future<MclPdfStatus?> getMclPdfStatus({int? userId}) async {
    try {
      final base = Uri.parse('$baseUrl/app/new-doctor-master/mcl-pdf-status');
      final uri = userId != null
          ? base.replace(queryParameters: {'user_id': userId.toString()})
          : base;
      final response = await http.get(uri, headers: await _getHeaders());
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic> &&
            body['error'] != true &&
            (body['status'] == true || body['data'] is Map)) {
          return MclPdfStatus.fromJson(body);
        }
      }
    } catch (e) {
      debugPrint('Error fetching MCL PDF status: $e');
    }
    return null;
  }

  Uri _resolvePdfBaseUri(String? pdfUrl) {
    final trimmedUrl = pdfUrl?.trim() ?? '';
    if (trimmedUrl.isEmpty) {
      throw Exception('PDF export URL not provided by server');
    }
    final rawUri = Uri.parse(trimmedUrl);
    return rawUri.hasScheme
        ? rawUri
        : Uri.parse(trimmedUrl.startsWith('/') ? baseUrl : '$baseUrl/')
            .resolveUri(rawUri);
  }

  Uri buildMclPdfExportUri({
    required String mclPdfUrl,
    String? search,
    String? visitCategory,
    String? speciality,
    String? routeName,
    String? approvalStatus,
    int? userId,
    bool download = true,
  }) {
    final resolvedUri = _resolvePdfBaseUri(mclPdfUrl);

    final params = Map<String, String>.from(resolvedUri.queryParameters);

    void putIfActive(String key, String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        params[key] = trimmed;
      } else {
        params.remove(key);
      }
    }

    putIfActive('search', search);
    putIfActive('visit_category', visitCategory);
    putIfActive('speciality', speciality);
    putIfActive('route_name', routeName);
    putIfActive('approval_status', approvalStatus);
    if (userId != null) {
      params['user_id'] = userId.toString();
    }
    if (download) {
      params['download'] = '1';
    } else {
      params.remove('download');
    }

    return resolvedUri.replace(queryParameters: params.isEmpty ? null : params);
  }

  String? _parsePdfFilenameFromHeaders(Map<String, String> headers) {
    String? rawDisposition;
    headers.forEach((key, value) {
      if (key.toLowerCase() == 'content-disposition') {
        rawDisposition = value;
      }
    });
    if (rawDisposition == null || rawDisposition!.trim().isEmpty) return null;

    final utf8Match = RegExp(
      r"filename\*=(?:UTF-8''|utf-8'')([^;\r\n]+)",
    ).firstMatch(rawDisposition!);
    if (utf8Match != null) {
      final decoded = Uri.decodeComponent(utf8Match.group(1)!.trim().replaceAll('"', ''));
      if (decoded.isNotEmpty) return decoded;
    }

    final plainMatch = RegExp(
      r'filename="?([^";\r\n]+)"?',
      caseSensitive: false,
    ).firstMatch(rawDisposition!);
    if (plainMatch != null) {
      final name = plainMatch.group(1)!.trim();
      if (name.isNotEmpty) return name;
    }
    return null;
  }

  Future<({Uint8List bytes, String? filename})> fetchPdfWithFilename(Uri uri) async {
    final token = await getToken();
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/pdf, application/json',
      },
    );

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final bytes = response.bodyBytes;
    final hasPdfMagic = bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;

    if (response.statusCode == 200 &&
        (contentType.contains('pdf') || hasPdfMagic)) {
      return (
        bytes: bytes,
        filename: _parsePdfFilenameFromHeaders(response.headers),
      );
    }

    final message = _errorMessageFromBody(response.body).trim();
    throw Exception(
      message.isNotEmpty
          ? message
          : 'Failed to export PDF (${response.statusCode})',
    );
  }

  Future<Uint8List> fetchMclPdfBytes(Uri uri) async {
    final result = await fetchPdfWithFilename(uri);
    return result.bytes;
  }

  // 3. Update Plan Status (The missing method causing your error)
  Future<void> updatePlanStatus(
    int planId,
    String status, {
    String? remark,
  }) async {
    // 1. Get the current Auth Token
    final token = await getToken();

    final url = Uri.parse('$baseUrl/app/tour-plans/$planId/status');

    // 2. Prepare the Request Body
    final Map<String, dynamic> body = {'status': status};

    // If a remark is provided (e.g., for Rejection), add it to the body
    if (remark != null && remark.isNotEmpty) {
      body['manager_remark'] = remark;
    }

    try {
      final response = await http.patch(
        // or http.post depending on your backend routes
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token', // standard auth header
        },
        body: json.encode(body),
      );

      // 3. Handle the Response
      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint("Success: Plan $planId updated to $status");
      } else {
        // Parse error message from backend if available
        final errorData = json.decode(response.body);
        throw Exception(errorData['message'] ?? 'Failed to update plan status');
      }
    } catch (e) {
      debugPrint("API Error: $e");
      throw Exception('Network error: Could not update status');
    }
  }

  Future<List<Doctor>> getDoctorsWithPlanStatus(
    int userId,
    DateTime date,
  ) async {
    final dateStr = date.toIso8601String().split('T').first;

    final response = await http.get(
      Uri.parse('$baseUrl/app/subordinate-doctors-plan/$userId?date=$dateStr'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return (data['data'] as List).map((x) => Doctor.fromJson(x)).toList();
    } else {
      throw Exception('Failed to load doctor plan status');
    }
  }

  Future<void> bulkActionPlan({
    required int planId,
    required String action,
    List<String>? dates,
    String? remark,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/tour-plan/bulk-action'),
      headers: await _getHeaders(),
      body: jsonEncode({
        'plan_id': planId,
        'action': action,
        'dates':
            dates, // List of date strings like ['2023-10-12', '2023-10-13']
        'remark': remark,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to perform bulk action: ${response.body}');
    }
  }

  Future<void> sendPasswordResetOtp(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/forgot-password/send-otp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );

    if (response.statusCode != 200) {
      final body = jsonDecode(response.body);
      throw Exception(body['message'] ?? "Failed to send OTP");
    }
  }

  Future<void> verifyPasswordResetOtp(String email, String otp) async {
    final response = await http.post(
      Uri.parse('$baseUrl/forgot-password/verify-otp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'otp': otp}),
    );

    if (response.statusCode != 200) {
      final body = jsonDecode(response.body);
      throw Exception(body['message'] ?? "Invalid OTP");
    }
  }

  Future<void> resetPasswordWithOtp(
    String email,
    String otp,
    String newPassword,
  ) async {
    final response = await http.post(
      Uri.parse('$baseUrl/forgot-password/reset'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'otp': otp, 'password': newPassword}),
    );

    if (response.statusCode != 200) {
      final body = jsonDecode(response.body);
      throw Exception(body['message'] ?? "Failed to reset password");
    }
  }

  Future<Map<String, dynamic>> getDailyCallReport(
    DateTime date, {
    int? userId,
  }) async {
    try {
      // Format date to YYYY-MM-DD
      final dateString = date.toIso8601String().split('T').first;

      // Build URL with query parameters
      String url = '$baseUrl/app/reports/daily-call?date=$dateString';
      if (userId != null) {
        url += '&user_id=$userId';
      }

      // Fetch from Laravel backend
      final response = await http.get(
        Uri.parse(url),
        headers:
            await _getHeaders(), // Assuming you have a method attaching the Bearer Token
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonResponse = jsonDecode(response.body);

        if (jsonResponse['success'] == true) {
          // Return the 'data' object which contains 'summary' and 'details'
          return jsonResponse['data'];
        } else {
          throw Exception(jsonResponse['message'] ?? 'Failed to load report');
        }
      } else {
        throw Exception('Server Error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('API Error: $e');
    }
  }

  // Fetch Doctors for Master List (Supports Subordinate Filtering)
  Future<List<dynamic>> getDoctorsMaster({int? userId}) async {
    try {
      String url = '$baseUrl/app/doctors/master';

      // Append the userId to the query string if a subordinate is selected
      if (userId != null) {
        url += '?user_id=$userId';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonResponse = jsonDecode(response.body);
        if (jsonResponse['success'] == true) {
          return jsonResponse['data'];
        } else {
          throw Exception(jsonResponse['message'] ?? 'Failed to load doctors');
        }
      } else {
        throw Exception('Server Error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('API Error: $e');
    }
  }

  Future<Map<String, dynamic>> getCallReport({
    required DateTime startDate,
    required DateTime endDate,
    int? userId,
  }) async {
    try {
      // 1. Format dates to string (e.g., "2024-02-20")
      final DateFormat formatter = DateFormat('yyyy-MM-dd');
      final String startStr = formatter.format(startDate);
      final String endStr = formatter.format(endDate);

      // 2. Prepare Query Parameters
      final Map<String, String> queryParams = {
        'start_date': startStr,
        'end_date': endStr,
      };

      // If a subordinate is selected, pass their ID.
      // If null, the backend should assume it's the logged-in user (Myself).
      if (userId != null) {
        queryParams['user_id'] = userId.toString();
      }

      // 3. Construct the full URI
      final uri = Uri.parse(
        '$baseUrl/app/reports/execution',
      ).replace(queryParameters: queryParams);

      // 4. Make the HTTP GET request
      final response = await http.get(uri, headers: await _getHeaders());

      // 5. Handle the Response
      if (response.statusCode == 200) {
        // Successfully fetched data
        return json.decode(response.body) as Map<String, dynamic>;
      } else {
        // Backend returned an error
        throw Exception(
          'Failed to load report: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e) {
      // Catch network errors or parsing errors
      throw Exception('Network or parsing error occurred: $e');
    }
  }

  Future<Map<String, dynamic>> uploadMasterData({
    PlatformFile? doctorFile, // Changed from File to PlatformFile
    PlatformFile? chemistFile, // Changed from File to PlatformFile
    required String assignedTo,
  }) async {
    final uri = Uri.parse('$baseUrl/app/upload-master-data');
    final request = http.MultipartRequest('POST', uri);

    final headers = await _getHeaders();
    request.headers.addAll(headers);

    request.fields['assigned_to'] = assignedTo;

    // Attach Doctor File using BYTES
    if (doctorFile != null && doctorFile.bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'doctor_file',
          doctorFile.bytes!,
          filename: doctorFile.name,
        ),
      );
    }

    // Attach Chemist File using BYTES
    if (chemistFile != null && chemistFile.bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'chemist_file',
          chemistFile.bytes!,
          filename: chemistFile.name,
        ),
      );
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body);
    } else {
      throw Exception("Upload failed: ${response.body}");
    }
  }

  Future<Map<String, dynamic>> getUploadedMasterData(
    String assignedToId,
  ) async {
    // Pass the assignedToId as a query parameter
    final url = Uri.parse('$baseUrl/app/master-data?assigned_to=$assignedToId');
    final headers = await _getHeaders();

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to load master data');
    }
  }

  // 1. Fetch Team Members for Dropdown (Reportee List)
  Future<List<Map<String, String>>> fetchTeamMembers() async {
    final token = await getToken();
    if (token == null) return [];

    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/app/manager/team',
        ), // Adjust if your backend route is different
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body)['data'] as List;
        return data
            .map(
              (e) => {
                // Always use the user_id for report filters, as the backend expects the user_id value under the 'employee_code' key.
                'id': (e['id'] ?? e['user_id'] ?? e['employee_id'] ?? '')
                    .toString(),
                'name': (e['name'] ?? e['employee_name'] ?? e['emp_name'] ?? '')
                    .toString(),
                'employee_code':
                    (e['employee_code'] ?? e['emp_code'] ?? e['id']).toString(),
                'employee_id': (e['employee_id'] ?? e['id'] ?? '').toString(),
                'designation': (e['designation'] ?? '').toString(),
                'head_qtr':
                    (e['head_qtr'] ?? e['hq'] ?? e['head_quarter'] ?? '').toString(),
                'hq':
                    (e['hq'] ?? e['head_qtr'] ?? e['head_quarter'] ?? '').toString(),
                'division': (e['division'] ?? '').toString(),
                'zone': (e['zone'] ?? e['zone_name'] ?? '').toString(),
                'state': (e['state'] ?? e['state_name'] ?? '').toString(),
              },
            )
            .toList();
      }
    } catch (e) {
      debugPrint("Error fetching team: $e");
    }
    return [];
  }

  // Added for manager attendance reporting. Summary keys stay backend-driven.
  Future<AttendanceApiResponse> fetchAttendance({
    required String fromDate,
    required String toDate,
    String? employeeCode,
    int? employeeId,
  }) async {
    final token = await getToken();
    if (token == null) {
      return const AttendanceApiResponse(
        success: false,
        fromDate: '',
        toDate: '',
        records: [],
      );
    }

    final uri = Uri.parse('$baseUrl/app/attendance').replace(
      queryParameters: {
        'from_date': fromDate,
        'to_date': toDate,
        if (employeeCode != null && employeeCode.trim().isNotEmpty)
          'employee_code': employeeCode.trim(),
        if (employeeId != null && employeeId > 0) 'employee_id': employeeId.toString(),
      },
    );

    final response = await http.get(uri, headers: await _getHeaders());
    if (response.statusCode == 200) {
      return AttendanceApiResponse.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }

    throw Exception(_errorMessageFromBody(response.body));
  }

  // Added for date tap details in the attendance calendar.
  Future<AttendanceDetailResponse> fetchAttendanceDetail({
    required String employeeCode,
    required String date,
    int? employeeId,
  }) async {
    final uri = Uri.parse('$baseUrl/app/attendance/detail').replace(
      queryParameters: {
        'employee_code': employeeCode,
        if (employeeId != null && employeeId > 0) 'employee_id': employeeId.toString(),
        'date': date,
      },
    );

    final response = await http.get(uri, headers: await _getHeaders());
    if (response.statusCode == 200) {
      return AttendanceDetailResponse.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }

    throw Exception(_errorMessageFromBody(response.body));
  }
/*
  // 2. Fetch Specific Report Data (Call Avg, TP Deviation, Summary, etc.)
  Future<List<dynamic>> fetchHierarchyReport(
  String reportType, {
  String? empCode,
  String? date,  // 👇 NEW: Added date param
  String? month, // 👇 NEW: Added month param
  String? year,  // 👇 NEW: Added year param
}) async {
  final token = await getToken();
  if (token == null) return [];

  // Map the Enum type to the API string type (e.g., ReportType.callAvg -> 'callAvg')
  String apiType = reportType.split('.').last;

  // 1. Construct Base URL
  String baseUrlString = '$baseUrl/app/manager/reports/$apiType';

  // 2. Build Query Parameters Map dynamically
  Map<String, String> queryParams = {};

  if (empCode != null && empCode != 'All Team') {
    queryParams['employee_code'] = empCode;
  }
  if (date != null && date.isNotEmpty) {
    queryParams['date'] = date;
  }
  if (month != null && month.isNotEmpty) {
    queryParams['month'] = month;
  }
  if (year != null && year.isNotEmpty) {
    queryParams['year'] = year;
  }

  // 3. Generate the final safely-encoded URI
  Uri uri = Uri.parse(baseUrlString);
  if (queryParams.isNotEmpty) {
    // This safely handles the '?' and '&' characters for you automatically
    uri = uri.replace(queryParameters: queryParams); 
  }

  try {
    final response = await http.get(
      uri, // 👇 Pass the nicely formatted URI here
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body)['data'];
    } else {
      print("API Error: ${response.statusCode} - ${response.body}");
    }
  } catch (e) {
    print("Error fetching report data: $e");
  }
  return [];
}*/

  // 2. Fetch Specific Report Data (Call Avg, TP Deviation, Summary, pobSummary ,etc.)
  Future<List<dynamic>> fetchHierarchyReport(
    String reportType, {
    String? empCode,
    required String startDate,
    required String endDate,
  }) async {
    final token = await getToken();
    if (token == null) return [];

    final String apiType = reportType.split('.').last;
    final String baseUrlString = '$baseUrl/app/manager/reports-new/$apiType';

    final Map<String, String> queryParams = {};
    if (empCode != null && empCode != 'All Team') {
      queryParams['employee_code'] = empCode;
    }

    queryParams['start_date'] = startDate;
    queryParams['end_date'] = endDate;

    Uri uri = Uri.parse(baseUrlString);
    if (queryParams.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParams);
    }

    try {
      final response = await http.get(uri, headers: await _getHeaders());

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['doctor_details'] is List) {
            return decoded['doctor_details'] as List<dynamic>;
          }
          if (decoded['data'] is Map<String, dynamic> &&
              decoded['data']['doctor_details'] is List) {
            return decoded['data']['doctor_details'] as List<dynamic>;
          }
        }
        return _safeExtractList(decoded);
      } else {
        debugPrint("API Error: ${response.statusCode} - ${response.body}");
      }
    } catch (e) {
      debugPrint("Error fetching report data: $e");
    }
    return [];
  }

  Future<List<dynamic>> fetchVisitSummaryDetail({
    required String employeeCode,
    required String startDate,
    required String endDate,
    required String visitType,
  }) async {
    final token = await getToken();
    if (token == null) return [];

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/app/employee/visit'),
        headers: await _getHeaders(),
        body: jsonEncode({
          'employee_code': employeeCode,
          'start_date': startDate,
          'end_date': endDate,
          'visit_type': visitType,
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['doctor_details'] is List) {
            return decoded['doctor_details'] as List<dynamic>;
          }
          if (decoded['data'] is Map<String, dynamic> &&
              decoded['data']['doctor_details'] is List) {
            return decoded['data']['doctor_details'] as List<dynamic>;
          }
        }
        return _safeExtractList(decoded);
      } else {
        // API error — return empty
      }
    } catch (e) {
      // Network or parsing error — return empty
    }
    return [];
  }

  List<dynamic> _safeExtractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map<String, dynamic>) {
      final dynamic data = decoded['data'];
      if (data is List) return data;
      if (data is Map<String, dynamic>) {
        if (data['records'] is List) return data['records'] as List<dynamic>;
        if (data['items'] is List) return data['items'] as List<dynamic>;
      }
      if (decoded['records'] is List) return decoded['records'] as List<dynamic>;
      if (decoded['items'] is List) return decoded['items'] as List<dynamic>;
    }
    return [];
  }
  Future<String?> getServerAppVersion() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/app/version'),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['version']; // e.g. "1.0.1"
      }
    } catch (e) {
      // Fails silently if offline
      return null;
    }
    return null;
  }

  // Future<List<Map<String, dynamic>>> fetchUserAreas() async {
  //   try {
  //     final response = await http.get(
  //       Uri.parse('$baseUrl/areas'),
  //       headers: await _getHeaders(),
  //     );
  //     if (response.statusCode == 200) {
  //       final resData = json.decode(response.body);
  //       return List<Map<String, dynamic>>.from(resData['data']);
  //     }
  //   } catch (e) {
  //     debugPrint("Error fetching areas: $e");
  //   }
  //   return [];
  // }

  Future<Map<String, dynamic>?> createArea(
    String areaName,
    String territoryType,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/areas'),
        headers: await _getHeaders(),
        body: json.encode({
          'area_name': areaName,
          'territory_type': territoryType, // SENDING NEW FIELD
        }),
      );
      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        return resData['data'];
      }
    } catch (e) {
      debugPrint("Error creating area: $e");
    }
    return null;
  }

  // GET monthly claims (Internet, Mobile, Hotel, etc.)
  Future<List<dynamic>> getMonthlyClaims(int month, int year) async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/monthly-claims?month=$month&year=$year'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      return json.decode(response.body)['data'] ?? [];
    }
    return [];
  }

  // GET Mobile & Internet rates from expense_rates by designation
  Future<Map<String, dynamic>> getMonthlyClaimRates() async {
    final token = await getToken();
    final response = await http.get(
      Uri.parse('$baseUrl/app/expense/claim-rates'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body));
    }
    return {'mobile': 0.0, 'internet': 0.0};
  }

  // DELETE a monthly claim (only allowed before the month is submitted)
  Future<void> deleteMonthlyClaim(int claimId) async {
    final token = await getToken();
    final response = await http.delete(
      Uri.parse('$baseUrl/app/expense/monthly-claim/$claimId'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception(
          json.decode(response.body)['message'] ?? 'Failed to delete claim');
    }
  }

  // DELETE a single daily expense (only allowed before the month is submitted)
  Future<void> deleteExpense(int expenseId) async {
    final token = await getToken();
    final response = await http.delete(
      Uri.parse('$baseUrl/app/expense/$expenseId'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception(
          json.decode(response.body)['message'] ?? 'Failed to delete expense');
    }
  }

  // POST add a monthly claim — amount auto-fetched server-side for Mobile/Internet
  // POST add a monthly claim (WEB SAFE)
  Future<void> addMonthlyClaim({
    required int month,
    required int year,
    required String claimType,
    double? amount,
    PlatformFile? bill, // CHANGED: from File to PlatformFile
  }) async {
    final token = await getToken();
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/app/expense/monthly-claim'),
    );
    
    request.headers.addAll({
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
    
    request.fields['month'] = month.toString();
    request.fields['year'] = year.toString();
    request.fields['claim_type'] = claimType;
    
    if (amount != null) {
      request.fields['amount'] = amount.toString();
    }

    // CHANGED: Use fromBytes for Web compatibility with path fallback on mobile
    if (bill != null) {
      List<int>? billBytes = bill.bytes;
      if (billBytes == null && !kIsWeb && bill.path != null && bill.path!.isNotEmpty) {
        try {
          final ioFile = io.File(bill.path!);
          if (ioFile.existsSync()) {
            billBytes = ioFile.readAsBytesSync();
          }
        } catch (_) {}
      }
      if (billBytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'bill', 
            billBytes, 
            filename: bill.name,
          ),
        );
      }
    }

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          json.decode(response.body)['message'] ?? 'Failed to add claim');
    }
  }

  Future<bool> saveAreaTourPlan(Map<String, dynamic> payload) async {
    final result = await saveAreaTourPlanWithResult(payload);
    return result['success'] == true;
  }

  Future<Map<String, dynamic>> saveAreaTourPlanWithResult(Map<String, dynamic> payload) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/tour-plan/save'),
        headers: await _getHeaders(),
        body: json.encode(payload),
      );
      final decoded = json.decode(response.body);
      if (response.statusCode == 200) {
        return {
          'success': true,
          'statusCode': 200,
          'message': decoded['message'] ?? 'Plan Saved Successfully',
          'data': decoded['data'],
        };
      } else {
        String errMsg = decoded['message'] ?? 'Failed to save plan';
        if (decoded['errors'] != null && decoded['errors'] is Map) {
          final errMap = decoded['errors'] as Map;
          if (errMap['doctor_ids'] is List) {
            errMsg = (errMap['doctor_ids'] as List).join('\n');
          }
        }
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': errMsg,
        };
      }
    } catch (e) {
      debugPrint("Error saving plan: $e");
      return {
        'success': false,
        'statusCode': 500,
        'message': e.toString(),
      };
    }
  }

  Future<Map<String, dynamic>> getDayLockStatus(String date, {int? employeeId}) async {
    try {
      String url = '$baseUrl/tour-plan/day-lock-status?date=$date';
      if (employeeId != null) {
        url += '&employee_id=$employeeId';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        return Map<String, dynamic>.from(decoded['data'] ?? {});
      }
    } catch (e) {
      debugPrint("Error getting day lock status: $e");
    }
    return {};
  }

  Future<List<Map<String, dynamic>>> getAvailableCampaigns({
    required String date,
    String? town,
    int? employeeId,
  }) async {
    try {
      String url = '$baseUrl/tour-plan/campaigns/available?date=$date';
      if (town != null && town.isNotEmpty) {
        url += '&town=${Uri.encodeComponent(town)}';
      }
      if (employeeId != null) {
        url += '&employee_id=$employeeId';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final campaigns = decoded['campaigns'];
        if (campaigns is List) {
          return List<Map<String, dynamic>>.from(campaigns);
        }
      }
    } catch (e) {
      debugPrint("Error getting available campaigns: $e");
    }
    return [];
  }

  Future<Map<String, dynamic>> getCampaignEligibleDoctors({
    required int campaignId,
    String? search,
    int? employeeId,
  }) async {
    try {
      String url = '$baseUrl/tour-plan/campaigns/$campaignId/doctors';
      List<String> queryParams = [];
      if (search != null && search.isNotEmpty) {
        queryParams.add('search=${Uri.encodeComponent(search)}');
      }
      if (employeeId != null) {
        queryParams.add('employee_id=$employeeId');
      }
      if (queryParams.isNotEmpty) {
        url += '?${queryParams.join('&')}';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e) {
      debugPrint("Error getting eligible campaign doctors: $e");
    }
    return {'doctors': []};
  }

  Future<Map<String, dynamic>?> getTourDayDetails(String date, {int? employeeId}) async {
    try {
      String url = '$baseUrl/tour-plan/day/details?date=$date';
      if (employeeId != null) {
        url += '&employee_id=$employeeId';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data']);
        }
      }
    } catch (e) {
      debugPrint("Error getting tour day details: $e");
    }
    return null;
  }

  Future<List<String>> getOnlyNfwActivities() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/nfw/only-nfw'),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final rawData = decoded is Map ? decoded['data'] : decoded;
        if (rawData is List) {
          final list = rawData
              .map<String>((item) {
                if (item is Map) {
                  return (item['name'] ??
                          item['value'] ??
                          item['activity'] ??
                          item['title'] ??
                          '')
                      .toString();
                }
                return item.toString();
              })
              .where((s) => s.trim().isNotEmpty)
              .toList();
          if (list.isNotEmpty) return list;
        }
      }
    } catch (e) {
      debugPrint("Error getting only NFW activities: $e");
    }
    return [];
  }

  Future<bool> bulkActionAreaPlan({
    required String action, // 'Approved' or 'Rejected'
    required List<String> dates,
    String? remark,
    required int targetUserId,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/tour-plan/bulk-action'),
        headers: await _getHeaders(),
        body: json.encode({
          'action': action,
          'dates': dates,
          'remark': remark,
          'user_id': targetUserId,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Error in bulk action: $e");
      return false;
    }
  }

  Future<List<dynamic>> getChemists({int? userId}) async {
    try {
      String url = '$baseUrl/app/chemists';
      if (userId != null) {
        url += '?user_id=$userId';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        return resData['data'];
      }
    } catch (e) {
      debugPrint("Error fetching chemists: $e");
    }
    return [];
  }

  Future<bool> addChemist(Map<String, dynamic> payload) async {
    try {
      final response = await http.post(
        Uri.parse(
          '$baseUrl/chemists/add-chemist',
        ), // Adjust endpoint to match Laravel
        headers: await _getHeaders(),
        body: json.encode(payload),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint("Error adding chemist: $e");
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getDoctorBrandSummary({int? userId}) async {
    try {
      final token = await getToken();
      final uri = userId != null
          ? Uri.parse('$baseUrl/app/brands/doctor-summary?user_id=$userId')
          : Uri.parse('$baseUrl/app/brands/doctor-summary');
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final raw = body['data'] ?? body;
        if (raw is List) return List<Map<String, dynamic>>.from(raw);
      }
    } catch (e) {
      debugPrint('Error fetching doctor brand summary: $e');
    }
    return [];
  }

  Future<bool> updateChemist(Map<String, dynamic> payload) async {
    try {
      final String chemistId = payload['id'];
      final response = await http.post(
        Uri.parse(
          '$baseUrl/app/chemists/update/$chemistId',
        ), // Adjust endpoint to match Laravel
        headers: await _getHeaders(),
        body: json.encode(payload),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Error updating chemist: $e");
      return false;
    }
  }

  Future<bool> saveChemistVisit(Map<String, dynamic> payload) async {
    final response = await http.post(
      Uri.parse('$baseUrl/app/chemist-reports/save'),
      headers: await _getHeaders(),
      body: json.encode(payload),
    );
    if (response.statusCode == 200) {
      return true;
    } else {
      final body = json.decode(response.body);
      throw Exception(body['message'] ?? 'Failed to save chemist visit');
    }
  }

  Future<List<dynamic>> getChemistVisitsByDate(String date) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/app/chemist-reports/date?date=$date'),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body)['data'];
      }
    } catch (e) {
      debugPrint("Error fetching chemist reports: $e");
    }
    return [];
  }

  Future<List<dynamic>> getChemistHistory(String chemistId, {int? userId}) async {
    try {
      String url = '$baseUrl/app/chemists/$chemistId/history';
      if (userId != null) {
        url += '?user_id=$userId';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        return resData['data'] ?? [];
      }
    } catch (e) {
      debugPrint("Error fetching chemist history: $e");
    }
    return [];
  }
  // Add this to your ApiService class
  Future<bool> saveDoctorSelection({
    required int? subordinateId, // Null if saving for self
    required Map<int, String> selections,
  }) async {
    try {
      // Convert the Map<int, String> to a list of objects for the API
      final List<Map<String, dynamic>> selectionPayload = selections.entries.map((e) => {
        'doctor_id': e.key,
        'category': e.value, // 'CORE_3', 'FRD_2', 'KBL'
      }).toList();

      // UNCOMMENT AND UPDATE WITH YOUR ACTUAL HTTP CALL
      final response = await http.post(
        Uri.parse('$baseUrl/app/save-doctor-selection'),
        headers: await _getHeaders(),
        body: jsonEncode({
          'subordinate_id': subordinateId, // Backend should use Auth user if this is null
          'selections': selectionPayload,
        }),
      );

      if (response.statusCode == 200) return true;
      return false;
      
      // Mocking success for now
      // await Future.delayed(const Duration(seconds: 1));
      // return true;
    } catch (e) {
      debugPrint("Error saving selections: $e");
      return false;
    }
  }
  Future<bool> approveDoctorSelection({required int subordinateId}) async {
    
    final url = Uri.parse('$baseUrl/app/approve-doctor-selection');

    try {
      final response = await http.post(
        url,
        headers: await _getHeaders(),
        body: jsonEncode({'subordinate_id': subordinateId}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        debugPrint("Failed to approve: ${response.body}");
        return false;
      }
    } catch (e) {
      debugPrint("API Error (approveDoctorSelection): $e");
      return false;
    }
  }
 // 1. FETCH MONTHLY PLANS & OVERALL MONTH STATUS
  Future<Map<String, dynamic>> getMonthlyAreaPlans(
    DateTime month, {
    int? userId,
    int? employeeId,
  }) async { 
    try {
      String monthStr = DateFormat('yyyy-MM').format(month);
      // Adjusted to ensure /app/ prefix is used
      String url = '$baseUrl/tour-plan/monthly?month=$monthStr';

      int? empId = employeeId;
      if (empId == null) {
        final currentUser = await getUser();
        if (currentUser != null && currentUser.employeeId > 0) {
          empId = currentUser.employeeId;
        } else {
          final prefs = await SharedPreferences.getInstance();
          final userString = prefs.getString('user_data');
          if (userString != null) {
            try {
              final map = jsonDecode(userString);
              if (map is Map) {
                empId = int.tryParse(map['employee_id']?.toString() ?? map['id']?.toString() ?? '');
              }
            } catch (_) {}
          }
        }
      }

      if (empId != null && empId > 0) {
        url += '&employee_id=$empId';
      }
      if (userId != null) {
        url += '&user_id=$userId';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        // Expecting backend to return { "data": { "month_status": "Pending", "plans": {...} } }
        if (resData is Map<String, dynamic>) {
          final data = resData['data'] ?? resData;
          if (data is Map<String, dynamic>) {
            return Map<String, dynamic>.from(data);
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching monthly plans: $e");
    }
    return {};
  }

 
  Future<List<CampaignFieldDefinition>> getCampaignAllFields({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cachedCampaignFields != null && _cachedCampaignFields!.isNotEmpty) {
      return _cachedCampaignFields!;
    }
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/tour-plan/campaigns/all-fields'),
        headers: await _getHeaders(),
      );
      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        final List list = (resData is Map)
            ? (resData['data'] ?? resData['campaigns'] ?? [])
            : (resData is List ? resData : []);
        _cachedCampaignFields = list
            .whereType<Map<String, dynamic>>()
            .map((e) => CampaignFieldDefinition.fromJson(e))
            .toList();
        return _cachedCampaignFields!;
      }
    } catch (e) {
      debugPrint("Error fetching campaign fields: $e");
    }
    return _cachedCampaignFields ?? [];
  }

  // 2. USER SUBMITS ENTIRE MONTH
  Future<Map<String, dynamic>> submitMonthPlan(
    DateTime month, {
    String? reason,
  }) async {
    try {
      String monthStr = DateFormat('yyyy-MM').format(month);
      final Map<String, dynamic> payload = {
        'month': monthStr,
      };
      if (reason != null && reason.trim().isNotEmpty) {
        payload['reason'] = reason.trim();
        payload['force_submit'] = true;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/tour-plan/submit-month'),
        headers: await _getHeaders(),
        body: json.encode(payload),
      );

      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      } else if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return {
        'success': response.statusCode == 200,
        'message': response.statusCode == 200
            ? 'Month Plan Submitted for Approval!'
            : 'Failed to submit month plan (Status: ${response.statusCode}).',
      };
    } catch (e) {
      debugPrint("Error submitting month plan: $e");
      return {
        'success': false,
        'message': e.toString().replaceAll('Exception: ', ''),
      };
    }
  }

  // 3. MANAGER REVIEWS ENTIRE MONTH (Replacing your mock at the bottom)
  Future<bool> reviewMonthPlan({
    required DateTime month, 
    required String action, // 'Approved' or 'Rejected'
    required String remark, 
    required int targetUserId
  }) async { 
    try {
      String monthStr = DateFormat('yyyy-MM').format(month);
      final response = await http.post(
        Uri.parse('$baseUrl/tour-plan/review-month'),
        headers: await _getHeaders(),
        body: json.encode({
          'month': monthStr,
          'action': action,
          'remark': remark,
          'user_id': targetUserId,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Error reviewing month plan: $e");
      return false;
    }
  }

  // 4. FETCH TOUR PLAN CAMPAIGN VALIDATION SUMMARY
  Future<Map<String, dynamic>> fetchTourPlanCampaignValidation({
    required int employeeId,
    required String month, // 'YYYY-MM'
  }) async {
    try {
      final url = Uri.parse('$baseUrl/tour-plan/campaign-visits/validate?employee_id=$employeeId&month=$month');
      final response = await http.get(
        url,
        headers: await _getHeaders(),
      );

      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      } else if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return {
        'success': response.statusCode == 200,
        'message': response.statusCode == 200 ? 'Success' : 'Server error: ${response.statusCode}',
      };
    } catch (e) {
      debugPrint("Error validating campaign visits: $e");
      return {
        'success': false,
        'message': e.toString().replaceAll('Exception: ', ''),
      };
    }
  }

  Future<List<TourPlanReasonItem>> fetchTourPlanReasonItems({
    required String type,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedReasonItems.containsKey(type) &&
        _cachedReasonItems[type]!.isNotEmpty) {
      return _cachedReasonItems[type]!;
    }
    try {
      final url = Uri.parse('$baseUrl/tour-plan/reasons?type=$type');
      final response = await http.get(
        url,
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final dynamic rawList = (decoded is Map)
            ? (decoded['data'] ??
                decoded['reasons'] ??
                decoded['result'] ??
                decoded['list'] ??
                [])
            : (decoded is List ? decoded : []);

        if (rawList is List) {
          final List<TourPlanReasonItem> items = [];
          for (final item in rawList) {
            if (item is Map) {
              items.add(TourPlanReasonItem.fromJson(Map<String, dynamic>.from(item)));
            } else if (item != null) {
              final s = item.toString().trim();
              if (s.isNotEmpty) {
                items.add(TourPlanReasonItem(
                  id: 0,
                  reasonType: type,
                  reasonText: s,
                  isOther: s.toLowerCase() == 'other',
                  sortOrder: 0,
                ));
              }
            }
          }
          if (items.isNotEmpty) {
            _cachedReasonItems[type] = items;
            _cachedTourPlanReasons[type] = items.map((e) => e.reasonText).toList();
          }
          return items;
        }
      } else {
        debugPrint("fetchTourPlanReasonItems($type) failed with status: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("Error fetching tour plan reason items ($type): $e");
    }
    return _cachedReasonItems[type] ?? [];
  }

  Future<List<String>> getTourPlanReasons({
    required String type,
    bool forceRefresh = false,
  }) async {
    final items = await fetchTourPlanReasonItems(type: type, forceRefresh: forceRefresh);
    return items.map((e) => e.reasonText).where((s) => s.isNotEmpty).toList();
  }

  Future<List<Map<String, dynamic>>> fetchUserAreas({
    int? userId,
    String? type,
    String? date,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (userId != null) {
        queryParams['user_id'] = userId.toString(); // Pass subordinate ID to Laravel
      }
      if (type != null && type.trim().isNotEmpty) {
        queryParams['type'] = type.trim();
      }
      if (date != null && date.trim().isNotEmpty) {
        queryParams['date'] = date.trim();
      }

      final uri = Uri.parse('$baseUrl/areas').replace(
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      final response = await http.get(
        uri,
        headers: await _getHeaders(),
      );
      
      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        if (resData is List) {
          return List<Map<String, dynamic>>.from(resData);
        } else if (resData is Map && resData['data'] is List) {
          return List<Map<String, dynamic>>.from(resData['data']);
        }
      }
    } catch (e) {
      debugPrint("Error fetching areas: $e");
    }
    return [];
  }

  // ==========================================
  // Campaign doctor selection Module Specific APIs (Duplicate of Brand Pathfinder APIs)
  // ==========================================

  Future<List<Map<String, dynamic>>> getBbaBrands({int? userId}) async {
    final token = await getToken();
    final uri = userId != null
        ? Uri.parse('$baseUrl/app/bba/brands?user_id=$userId')
        : Uri.parse('$baseUrl/app/bba/brands');
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(json.decode(response.body)['data'] ?? []);
    }
    throw Exception('Failed to load BBA brands');
  }

  Future<Map<String, dynamic>> getBbaBrandDoctors(int brandId, {int? userId}) async {
    final token = await getToken();
    final uri = userId != null
        ? Uri.parse('$baseUrl/app/bba/brands/$brandId/doctors?user_id=$userId')
        : Uri.parse('$baseUrl/app/bba/brands/$brandId/doctors');
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) return json.decode(response.body);
    throw Exception('Failed to load BBA brand doctors');
  }

  Future<void> addDoctorsToBbaBrand(int brandId, List<int> doctorIds) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/bba/brands/$brandId/doctors'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'doctor_ids': doctorIds}),
    );
    if (response.statusCode != 200) throw Exception(json.decode(response.body)['message'] ?? 'Failed to add doctors to BBA brand');
  }

  Future<void> removeDoctorFromBbaBrand(int brandId, int doctorId) async {
    final token = await getToken();
    final response = await http.delete(
      Uri.parse('$baseUrl/app/bba/brands/$brandId/doctors/$doctorId'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) throw Exception(json.decode(response.body)['message'] ?? 'Failed to remove doctor from BBA brand');
  }

  Future<void> submitBbaBrandsForApproval() async {
    final token = await getToken();
    final user = await getUser();
    final response = await http.post(
      Uri.parse('$baseUrl/app/bba/brands/submit'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'user_id': user?.employeeId}),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to submit BBA brands for approval');
    }
  }

  Future<void> approveBbaBrandList(int userId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/bba/brands/$userId/approve'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to approve BBA brand list');
    }
  }

  Future<void> rejectBbaBrandList(int userId, String reason) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/bba/brands/$userId/reject'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'reason': reason}),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to reject BBA brand list');
    }
  }

  Future<List<Map<String, dynamic>>> getMyBbaDoctorList({int? brandId, int? isCampaign}) async {
    final token = await getToken();
    
    List<String> queryParams = [];
    if (brandId != null) queryParams.add('brand_id=$brandId');
    if (isCampaign != null) queryParams.add('is_campaign=$isCampaign');
    
    String url = '$baseUrl/app/bba/doctors/my-list';
    if (queryParams.isNotEmpty) {
      url += '?' + queryParams.join('&');
    }
    
    final response = await http.get(
      Uri.parse(url),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(json.decode(response.body)['data'] ?? []);
    }
    try {
      final errBody = json.decode(response.body);
      final msg = errBody['message']?.toString() ?? errBody['error']?.toString();
      if (msg != null && msg.isNotEmpty) throw Exception(msg);
    } catch (parseErr) {
      if (parseErr is Exception) rethrow;
    }
    throw Exception('Failed to load doctor list (HTTP ${response.statusCode})');
  }

  Future<List<Map<String, dynamic>>> getDoctorBbaBrandSummary({int? userId}) async {
    try {
      final token = await getToken();
      final uri = userId != null
          ? Uri.parse('$baseUrl/app/bba/brands/doctor-summary?user_id=$userId')
          : Uri.parse('$baseUrl/app/bba/brands/doctor-summary');
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final raw = body['data'] ?? body;
        if (raw is List) return List<Map<String, dynamic>>.from(raw);
      }
    } catch (e) {
      debugPrint('Error fetching BBA doctor brand summary: $e');
    }
    return [];
  }

  // CHEMIST SELECTION — Field Operations
  /// GET /chemists/categories
  Future<Map<String, dynamic>> getChemistCategoryList({int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/categories${id != null ? '?employee_id=$id' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return Map<String, dynamic>.from(body['data'] ?? {});
    }
    throw Exception('Failed to load chemist categories');
  }

  /// GET /chemists/master
  Future<Map<String, dynamic>> getChemistMasterList({int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/master${id != null ? '?employee_id=$id' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return Map<String, dynamic>.from(body['data'] ?? {});
    }
    throw Exception('Failed to load chemist master list');
  }

  /// GET /chemists/my-list
  Future<List<Map<String, dynamic>>> getMySelectedChemistList({int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/my-list${id != null ? '?employee_id=$id' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return List<Map<String, dynamic>>.from(body['data'] ?? []);
    }
    throw Exception('Failed to load my chemist list');
  }

  /// POST /chemists/save-draft

  Future<void> saveChemistDraft(
    List<Map<String, dynamic>> chemists, {
    int? employeeId,
    String? monthCycle,
  }) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;

    final bodyData = <String, dynamic>{
      'chemists': chemists.map((c) => {
        'chemist_id': c['chemist_id'],
        'source': c['source'],
        if (c['category'] != null) 'category': c['category'],
        'is_selected': c['is_selected'] ?? true,
      }).toList(),
    };
    if (monthCycle != null) bodyData['month_cycle'] = monthCycle;
    if (id != null) bodyData['employee_id'] = id;

    final response = await http.post(
      Uri.parse('$baseUrl/chemists/save-draft'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to save draft');
    }
  }

  /// POST /chemists/submit

  Future<void> submitChemistListForApproval(
    List<Map<String, dynamic>> chemists, {
    int? employeeId,
    String? monthCycle,
  }) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;

    final bodyData = <String, dynamic>{
      'chemists': chemists.map((c) => {
        'chemist_id': c['chemist_id'],
        'name': c['name'],
        'source': c['source'],
        'category': c['category'],
        'is_selected': c['is_selected'] ?? true,
      }).toList(),
    };
    if (monthCycle != null) bodyData['month_cycle'] = monthCycle;
    if (id != null) bodyData['employee_id'] = id;

    final response = await http.post(
      Uri.parse('$baseUrl/chemists/submit'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to submit chemist list');
    }
  }

  /// GET /chemists/status
  Future<Map<String, dynamic>> getChemistApprovalStatus({int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/status${id != null ? '?employee_id=$id' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return Map<String, dynamic>.from(body['data'] ?? {});
    }
    throw Exception('Failed to load chemist status');
  }

  /// GET /chemists/approvals
  Future<List<Map<String, dynamic>>> getChemistApprovalRequests({int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final id = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/approvals${id != null ? '?employee_id=$id' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      final raw = body['data'];
      if (raw is List) {
        return List<Map<String, dynamic>>.from(raw);
      }
      // Some backends wrap list in a key
      if (raw is Map && raw['requests'] is List) {
        return List<Map<String, dynamic>>.from(raw['requests']);
      }
      return [];
    }
    throw Exception('Failed to load chemist approval requests');
  }

  /// GET /chemists/approvals/{id}
  Future<Map<String, dynamic>> getChemistApprovalRequestDetail(int id, {int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final empId = employeeId ?? user?.employeeId;
    final url = '$baseUrl/chemists/approvals/$id${empId != null ? '?employee_id=$empId' : ''}';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      final raw = body['data'];
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return Map<String, dynamic>.from(body);
    }
    throw Exception('Failed to load approval detail');
  }

  /// POST /chemists/approvals/{id}/action
  Future<void> processChemistApprovalAction(
    int id,
    String action, {
    String? reason,
    int? employeeId,
  }) async {
    final token = await getToken();
    final user = await getUser();
    final empId = employeeId ?? user?.employeeId;
    final bodyData = <String, dynamic>{'action': action};
    if (reason != null && reason.isNotEmpty) bodyData['reason'] = reason;
    if (empId != null) bodyData['employee_id'] = empId;

    final response = await http.post(
      Uri.parse('$baseUrl/chemists/approvals/$id/action'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to process approval action');
    }
  }

  /// GET /chemists/approvals?employee_id={subId}
  Future<Map<String, dynamic>> getChemistApprovalByEmployee(int employeeId) async {
    final token = await getToken();
    final url = '$baseUrl/chemists/approvals?employee_id=$employeeId';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      final raw = body['data'];
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return Map<String, dynamic>.from(body);
    }
    throw Exception('Failed to load employee approval: ${response.statusCode}');
  }

  /// POST /chemists/approvals/{requestId}/approve
  Future<void> approveChemistRequest(int requestId, {int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final bodyData = <String, dynamic>{};
    final empId = employeeId ?? user?.employeeId;
    if (empId != null) bodyData['employee_id'] = empId;
    if (user?.employeeId != null) bodyData['approver_id'] = user!.employeeId;

    final response = await http.post(
      Uri.parse('$baseUrl/chemists/approvals/$requestId/approve'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to approve chemist list');
    }
  }

  /// POST /chemists/approvals/{requestId}/reject
  Future<void> rejectChemistRequest(int requestId, {String? reason, int? employeeId}) async {
    final token = await getToken();
    final user = await getUser();
    final bodyData = <String, dynamic>{};
    if (reason != null && reason.isNotEmpty) bodyData['reason'] = reason;
    final empId = employeeId ?? user?.employeeId;
    if (empId != null) bodyData['employee_id'] = empId;
    if (user?.employeeId != null) bodyData['approver_id'] = user!.employeeId;

    final response = await http.post(
      Uri.parse('$baseUrl/chemists/approvals/$requestId/reject'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Failed to reject chemist list');
    }
  }

  // ─── DOCTOR BRAND PRIORITY APIs ──────────────────────────────────────────

  /// 1. GET /api/app/doctor-brand-priority/brands
  Future<Map<String, dynamic>> getDoctorBrandPriorityBrands({
    int? userId,
    int? doctorId,
  }) async {
    final token = await getToken();
    final queryParams = <String, String>{};
    if (userId != null) queryParams['user_id'] = userId.toString();
    if (doctorId != null) queryParams['doctor_id'] = doctorId.toString();

    var uri = Uri.parse('$baseUrl/app/doctor-brand-priority/brands');
    if (queryParams.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParams);
    }
    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 2. GET /api/app/doctor-brand-priority/doctors
  Future<Map<String, dynamic>> getDoctorBrandPriorityDoctors({
    String? search,
    String? speciality,
    String? filter,
    int? userId,
  }) async {
    final token = await getToken();
    final queryParams = <String, String>{};
    if (search != null && search.isNotEmpty) queryParams['search'] = search;
    if (speciality != null && speciality.isNotEmpty) queryParams['speciality'] = speciality;
    if (filter != null && filter.isNotEmpty) queryParams['filter'] = filter;
    if (userId != null) queryParams['user_id'] = userId.toString();

    var uri = Uri.parse('$baseUrl/app/doctor-brand-priority/doctors');
    if (queryParams.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParams);
    }

    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 3. GET /api/app/doctor-brand-priority/doctors/{doctorId}
  Future<Map<String, dynamic>> getSingleDoctorBrandPriority(
    int doctorId, {
    String? date,
    int? userId,
  }) async {
    final token = await getToken();
    final queryParams = <String, String>{};
    if (date != null && date.isNotEmpty) queryParams['date'] = date;
    if (userId != null) queryParams['user_id'] = userId.toString();

    var uri = Uri.parse('$baseUrl/app/doctor-brand-priority/doctors/$doctorId');
    if (queryParams.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParams);
    }

    final response = await http.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 4. POST /api/app/doctor-brand-priority/doctors/{doctorId}
  Future<Map<String, dynamic>> saveDoctorBrandPriority(
    int doctorId,
    List<Map<String, dynamic>> priorities, {
    String? preferredCallDays,
    String? preferredCallTime,
    List<Map<String, String>>? preferredCallSchedule,
  }) async {
    final token = await getToken();
    final bodyData = <String, dynamic>{
      'priorities': priorities,
      if (preferredCallSchedule != null && preferredCallSchedule.isNotEmpty)
        'preferred_call_schedule': preferredCallSchedule
      else ...{
        if (preferredCallDays != null && preferredCallDays.trim().isNotEmpty)
          'preferred_call_days': preferredCallDays.trim(),
        if (preferredCallTime != null && preferredCallTime.trim().isNotEmpty)
          'preferred_call_time': preferredCallTime.trim(),
      },
    };
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/doctors/$doctorId'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 5. POST /api/app/doctor-brand-priority/doctors/bulk-save
  Future<Map<String, dynamic>> bulkSaveDoctorBrandPriority(
    List<Map<String, dynamic>> items,
  ) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/doctors/bulk-save'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'items': items}),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 6. POST /api/app/doctor-brand-priority/submit
  Future<Map<String, dynamic>> submitDoctorBrandPriority() async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/submit'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({}),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 7a. POST /api/app/doctor-brand-priority/{userId}/approve
  Future<Map<String, dynamic>> approveDoctorBrandPriority(int userId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/$userId/approve'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({}),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 7b. POST /api/app/doctor-brand-priority/{userId}/reject
  Future<Map<String, dynamic>> rejectDoctorBrandPriority(
    int userId, {
    String? reason,
  }) async {
    final token = await getToken();
    final bodyData = <String, dynamic>{};
    if (reason != null && reason.trim().isNotEmpty) {
      bodyData['reason'] = reason.trim();
    }
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/$userId/reject'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(bodyData),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }

  /// 7c. POST /api/app/doctor-brand-priority/{userId}/unlock
  Future<Map<String, dynamic>> unlockDoctorBrandPriority(int userId) async {
    final token = await getToken();
    final response = await http.post(
      Uri.parse('$baseUrl/app/doctor-brand-priority/$userId/unlock'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({}),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded);
    }
    throw Exception(_errorMessageFromBody(response.body));
  }
}
