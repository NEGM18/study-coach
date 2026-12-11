// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'lecture_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$LectureDto {

 int get lectureId; int get courseId; String get title; String get sourceType; String get status; DateTime get createdAt;
/// Create a copy of LectureDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LectureDtoCopyWith<LectureDto> get copyWith => _$LectureDtoCopyWithImpl<LectureDto>(this as LectureDto, _$identity);

  /// Serializes this LectureDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as LectureDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LectureDto&&(identical(other.lectureId, _this.lectureId) || other.lectureId == _this.lectureId)&&(identical(other.courseId, _this.courseId) || other.courseId == _this.courseId)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.sourceType, _this.sourceType) || other.sourceType == _this.sourceType)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as LectureDto;
  return Object.hash(runtimeType,_this.lectureId,_this.courseId,_this.title,_this.sourceType,_this.status,_this.createdAt);
}

@override
String toString() {
  final _this = this as LectureDto;
  return 'LectureDto(lectureId: ${_this.lectureId}, courseId: ${_this.courseId}, title: ${_this.title}, sourceType: ${_this.sourceType}, status: ${_this.status}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $LectureDtoCopyWith<$Res>  {
  factory $LectureDtoCopyWith(LectureDto value, $Res Function(LectureDto) _then) = _$LectureDtoCopyWithImpl;
@useResult
$Res call({
 int lectureId, int courseId, String title, String sourceType, String status, DateTime createdAt
});




}
/// @nodoc
class _$LectureDtoCopyWithImpl<$Res>
    implements $LectureDtoCopyWith<$Res> {
  _$LectureDtoCopyWithImpl(this._self, this._then);

  final LectureDto _self;
  final $Res Function(LectureDto) _then;

/// Create a copy of LectureDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lectureId = null,Object? courseId = null,Object? title = null,Object? sourceType = null,Object? status = null,Object? createdAt = null,}) {
  return _then(LectureDto(
lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,sourceType: null == sourceType ? _self.sourceType : sourceType // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [LectureDto].
extension LectureDtoPatterns on LectureDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LectureDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LectureDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LectureDto value)  $default,){
final _that = this;
switch (_that) {
case _LectureDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LectureDto value)?  $default,){
final _that = this;
switch (_that) {
case _LectureDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int lectureId,  int courseId,  String title,  String sourceType,  String status,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LectureDto() when $default != null:
return $default(_that.lectureId,_that.courseId,_that.title,_that.sourceType,_that.status,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int lectureId,  int courseId,  String title,  String sourceType,  String status,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _LectureDto():
return $default(_that.lectureId,_that.courseId,_that.title,_that.sourceType,_that.status,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int lectureId,  int courseId,  String title,  String sourceType,  String status,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _LectureDto() when $default != null:
return $default(_that.lectureId,_that.courseId,_that.title,_that.sourceType,_that.status,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _LectureDto extends LectureDto {
  const _LectureDto({required this.lectureId, required this.courseId, required this.title, required this.sourceType, required this.status, required this.createdAt}): super._();
  factory _LectureDto.fromJson(Map<String, dynamic> json) => _$LectureDtoFromJson(json);

@override final  int lectureId;
@override final  int courseId;
@override final  String title;
@override final  String sourceType;
@override final  String status;
@override final  DateTime createdAt;

/// Create a copy of LectureDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LectureDtoCopyWith<_LectureDto> get copyWith => __$LectureDtoCopyWithImpl<_LectureDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$LectureDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LectureDto&&(identical(other.lectureId, lectureId) || other.lectureId == lectureId)&&(identical(other.courseId, courseId) || other.courseId == courseId)&&(identical(other.title, title) || other.title == title)&&(identical(other.sourceType, sourceType) || other.sourceType == sourceType)&&(identical(other.status, status) || other.status == status)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lectureId,courseId,title,sourceType,status,createdAt);
}

@override
String toString() {
    return 'LectureDto(lectureId: $lectureId, courseId: $courseId, title: $title, sourceType: $sourceType, status: $status, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$LectureDtoCopyWith<$Res> implements $LectureDtoCopyWith<$Res> {
  factory _$LectureDtoCopyWith(_LectureDto value, $Res Function(_LectureDto) _then) = __$LectureDtoCopyWithImpl;
@override @useResult
$Res call({
 int lectureId, int courseId, String title, String sourceType, String status, DateTime createdAt
});




}
/// @nodoc
class __$LectureDtoCopyWithImpl<$Res>
    implements _$LectureDtoCopyWith<$Res> {
  __$LectureDtoCopyWithImpl(this._self, this._then);

  final _LectureDto _self;
  final $Res Function(_LectureDto) _then;

/// Create a copy of LectureDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lectureId = null,Object? courseId = null,Object? title = null,Object? sourceType = null,Object? status = null,Object? createdAt = null,}) {
  return _then(_LectureDto(
lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,sourceType: null == sourceType ? _self.sourceType : sourceType // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$QueuedLectureDto {

 int get lectureId; int get jobId; String get status;
/// Create a copy of QueuedLectureDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$QueuedLectureDtoCopyWith<QueuedLectureDto> get copyWith => _$QueuedLectureDtoCopyWithImpl<QueuedLectureDto>(this as QueuedLectureDto, _$identity);

  /// Serializes this QueuedLectureDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as QueuedLectureDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is QueuedLectureDto&&(identical(other.lectureId, _this.lectureId) || other.lectureId == _this.lectureId)&&(identical(other.jobId, _this.jobId) || other.jobId == _this.jobId)&&(identical(other.status, _this.status) || other.status == _this.status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as QueuedLectureDto;
  return Object.hash(runtimeType,_this.lectureId,_this.jobId,_this.status);
}

@override
String toString() {
  final _this = this as QueuedLectureDto;
  return 'QueuedLectureDto(lectureId: ${_this.lectureId}, jobId: ${_this.jobId}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $QueuedLectureDtoCopyWith<$Res>  {
  factory $QueuedLectureDtoCopyWith(QueuedLectureDto value, $Res Function(QueuedLectureDto) _then) = _$QueuedLectureDtoCopyWithImpl;
@useResult
$Res call({
 int lectureId, int jobId, String status
});




}
/// @nodoc
class _$QueuedLectureDtoCopyWithImpl<$Res>
    implements $QueuedLectureDtoCopyWith<$Res> {
  _$QueuedLectureDtoCopyWithImpl(this._self, this._then);

  final QueuedLectureDto _self;
  final $Res Function(QueuedLectureDto) _then;

/// Create a copy of QueuedLectureDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lectureId = null,Object? jobId = null,Object? status = null,}) {
  return _then(QueuedLectureDto(
lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,jobId: null == jobId ? _self.jobId : jobId // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [QueuedLectureDto].
extension QueuedLectureDtoPatterns on QueuedLectureDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _QueuedLectureDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _QueuedLectureDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _QueuedLectureDto value)  $default,){
final _that = this;
switch (_that) {
case _QueuedLectureDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _QueuedLectureDto value)?  $default,){
final _that = this;
switch (_that) {
case _QueuedLectureDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int lectureId,  int jobId,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _QueuedLectureDto() when $default != null:
return $default(_that.lectureId,_that.jobId,_that.status);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int lectureId,  int jobId,  String status)  $default,) {final _that = this;
switch (_that) {
case _QueuedLectureDto():
return $default(_that.lectureId,_that.jobId,_that.status);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int lectureId,  int jobId,  String status)?  $default,) {final _that = this;
switch (_that) {
case _QueuedLectureDto() when $default != null:
return $default(_that.lectureId,_that.jobId,_that.status);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _QueuedLectureDto extends QueuedLectureDto {
  const _QueuedLectureDto({required this.lectureId, required this.jobId, required this.status}): super._();
  factory _QueuedLectureDto.fromJson(Map<String, dynamic> json) => _$QueuedLectureDtoFromJson(json);

@override final  int lectureId;
@override final  int jobId;
@override final  String status;

/// Create a copy of QueuedLectureDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$QueuedLectureDtoCopyWith<_QueuedLectureDto> get copyWith => __$QueuedLectureDtoCopyWithImpl<_QueuedLectureDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$QueuedLectureDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _QueuedLectureDto&&(identical(other.lectureId, lectureId) || other.lectureId == lectureId)&&(identical(other.jobId, jobId) || other.jobId == jobId)&&(identical(other.status, status) || other.status == status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lectureId,jobId,status);
}

@override
String toString() {
    return 'QueuedLectureDto(lectureId: $lectureId, jobId: $jobId, status: $status)';
}


}

/// @nodoc
abstract mixin class _$QueuedLectureDtoCopyWith<$Res> implements $QueuedLectureDtoCopyWith<$Res> {
  factory _$QueuedLectureDtoCopyWith(_QueuedLectureDto value, $Res Function(_QueuedLectureDto) _then) = __$QueuedLectureDtoCopyWithImpl;
@override @useResult
$Res call({
 int lectureId, int jobId, String status
});




}
/// @nodoc
class __$QueuedLectureDtoCopyWithImpl<$Res>
    implements _$QueuedLectureDtoCopyWith<$Res> {
  __$QueuedLectureDtoCopyWithImpl(this._self, this._then);

  final _QueuedLectureDto _self;
  final $Res Function(_QueuedLectureDto) _then;

/// Create a copy of QueuedLectureDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lectureId = null,Object? jobId = null,Object? status = null,}) {
  return _then(_QueuedLectureDto(
lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,jobId: null == jobId ? _self.jobId : jobId // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$LectureChunkDto {

 String get chunkId; int get courseId; int get lectureId; String get text; String get lang; int? get slideNo; int? get topicId; double? get topicConfidence; double? get startS; double? get endS;
/// Create a copy of LectureChunkDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LectureChunkDtoCopyWith<LectureChunkDto> get copyWith => _$LectureChunkDtoCopyWithImpl<LectureChunkDto>(this as LectureChunkDto, _$identity);

  /// Serializes this LectureChunkDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as LectureChunkDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LectureChunkDto&&(identical(other.chunkId, _this.chunkId) || other.chunkId == _this.chunkId)&&(identical(other.courseId, _this.courseId) || other.courseId == _this.courseId)&&(identical(other.lectureId, _this.lectureId) || other.lectureId == _this.lectureId)&&(identical(other.text, _this.text) || other.text == _this.text)&&(identical(other.lang, _this.lang) || other.lang == _this.lang)&&(identical(other.slideNo, _this.slideNo) || other.slideNo == _this.slideNo)&&(identical(other.topicId, _this.topicId) || other.topicId == _this.topicId)&&(identical(other.topicConfidence, _this.topicConfidence) || other.topicConfidence == _this.topicConfidence)&&(identical(other.startS, _this.startS) || other.startS == _this.startS)&&(identical(other.endS, _this.endS) || other.endS == _this.endS));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as LectureChunkDto;
  return Object.hash(runtimeType,_this.chunkId,_this.courseId,_this.lectureId,_this.text,_this.lang,_this.slideNo,_this.topicId,_this.topicConfidence,_this.startS,_this.endS);
}

@override
String toString() {
  final _this = this as LectureChunkDto;
  return 'LectureChunkDto(chunkId: ${_this.chunkId}, courseId: ${_this.courseId}, lectureId: ${_this.lectureId}, text: ${_this.text}, lang: ${_this.lang}, slideNo: ${_this.slideNo}, topicId: ${_this.topicId}, topicConfidence: ${_this.topicConfidence}, startS: ${_this.startS}, endS: ${_this.endS})';
}


}

/// @nodoc
abstract mixin class $LectureChunkDtoCopyWith<$Res>  {
  factory $LectureChunkDtoCopyWith(LectureChunkDto value, $Res Function(LectureChunkDto) _then) = _$LectureChunkDtoCopyWithImpl;
@useResult
$Res call({
 String chunkId, int courseId, int lectureId, String text, String lang, int? slideNo, int? topicId, double? topicConfidence, double? startS, double? endS
});




}
/// @nodoc
class _$LectureChunkDtoCopyWithImpl<$Res>
    implements $LectureChunkDtoCopyWith<$Res> {
  _$LectureChunkDtoCopyWithImpl(this._self, this._then);

  final LectureChunkDto _self;
  final $Res Function(LectureChunkDto) _then;

/// Create a copy of LectureChunkDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? chunkId = null,Object? courseId = null,Object? lectureId = null,Object? text = null,Object? lang = null,Object? slideNo = freezed,Object? topicId = freezed,Object? topicConfidence = freezed,Object? startS = freezed,Object? endS = freezed,}) {
  return _then(LectureChunkDto(
chunkId: null == chunkId ? _self.chunkId : chunkId // ignore: cast_nullable_to_non_nullable
as String,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,lang: null == lang ? _self.lang : lang // ignore: cast_nullable_to_non_nullable
as String,slideNo: freezed == slideNo ? _self.slideNo : slideNo // ignore: cast_nullable_to_non_nullable
as int?,topicId: freezed == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int?,topicConfidence: freezed == topicConfidence ? _self.topicConfidence : topicConfidence // ignore: cast_nullable_to_non_nullable
as double?,startS: freezed == startS ? _self.startS : startS // ignore: cast_nullable_to_non_nullable
as double?,endS: freezed == endS ? _self.endS : endS // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}

}


/// Adds pattern-matching-related methods to [LectureChunkDto].
extension LectureChunkDtoPatterns on LectureChunkDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LectureChunkDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LectureChunkDto() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LectureChunkDto value)  $default,){
final _that = this;
switch (_that) {
case _LectureChunkDto():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LectureChunkDto value)?  $default,){
final _that = this;
switch (_that) {
case _LectureChunkDto() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String chunkId,  int courseId,  int lectureId,  String text,  String lang,  int? slideNo,  int? topicId,  double? topicConfidence,  double? startS,  double? endS)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LectureChunkDto() when $default != null:
return $default(_that.chunkId,_that.courseId,_that.lectureId,_that.text,_that.lang,_that.slideNo,_that.topicId,_that.topicConfidence,_that.startS,_that.endS);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String chunkId,  int courseId,  int lectureId,  String text,  String lang,  int? slideNo,  int? topicId,  double? topicConfidence,  double? startS,  double? endS)  $default,) {final _that = this;
switch (_that) {
case _LectureChunkDto():
return $default(_that.chunkId,_that.courseId,_that.lectureId,_that.text,_that.lang,_that.slideNo,_that.topicId,_that.topicConfidence,_that.startS,_that.endS);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String chunkId,  int courseId,  int lectureId,  String text,  String lang,  int? slideNo,  int? topicId,  double? topicConfidence,  double? startS,  double? endS)?  $default,) {final _that = this;
switch (_that) {
case _LectureChunkDto() when $default != null:
return $default(_that.chunkId,_that.courseId,_that.lectureId,_that.text,_that.lang,_that.slideNo,_that.topicId,_that.topicConfidence,_that.startS,_that.endS);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(fieldRename: FieldRename.snake)
class _LectureChunkDto extends LectureChunkDto {
  const _LectureChunkDto({required this.chunkId, required this.courseId, required this.lectureId, required this.text, this.lang = 'ar', this.slideNo, this.topicId, this.topicConfidence, this.startS, this.endS}): super._();
  factory _LectureChunkDto.fromJson(Map<String, dynamic> json) => _$LectureChunkDtoFromJson(json);

@override final  String chunkId;
@override final  int courseId;
@override final  int lectureId;
@override final  String text;
@override@JsonKey() final  String lang;
@override final  int? slideNo;
@override final  int? topicId;
@override final  double? topicConfidence;
@override final  double? startS;
@override final  double? endS;

/// Create a copy of LectureChunkDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LectureChunkDtoCopyWith<_LectureChunkDto> get copyWith => __$LectureChunkDtoCopyWithImpl<_LectureChunkDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$LectureChunkDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LectureChunkDto&&(identical(other.chunkId, chunkId) || other.chunkId == chunkId)&&(identical(other.courseId, courseId) || other.courseId == courseId)&&(identical(other.lectureId, lectureId) || other.lectureId == lectureId)&&(identical(other.text, text) || other.text == text)&&(identical(other.lang, lang) || other.lang == lang)&&(identical(other.slideNo, slideNo) || other.slideNo == slideNo)&&(identical(other.topicId, topicId) || other.topicId == topicId)&&(identical(other.topicConfidence, topicConfidence) || other.topicConfidence == topicConfidence)&&(identical(other.startS, startS) || other.startS == startS)&&(identical(other.endS, endS) || other.endS == endS));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,chunkId,courseId,lectureId,text,lang,slideNo,topicId,topicConfidence,startS,endS);
}

@override
String toString() {
    return 'LectureChunkDto(chunkId: $chunkId, courseId: $courseId, lectureId: $lectureId, text: $text, lang: $lang, slideNo: $slideNo, topicId: $topicId, topicConfidence: $topicConfidence, startS: $startS, endS: $endS)';
}


}

/// @nodoc
abstract mixin class _$LectureChunkDtoCopyWith<$Res> implements $LectureChunkDtoCopyWith<$Res> {
  factory _$LectureChunkDtoCopyWith(_LectureChunkDto value, $Res Function(_LectureChunkDto) _then) = __$LectureChunkDtoCopyWithImpl;
@override @useResult
$Res call({
 String chunkId, int courseId, int lectureId, String text, String lang, int? slideNo, int? topicId, double? topicConfidence, double? startS, double? endS
});




}
/// @nodoc
class __$LectureChunkDtoCopyWithImpl<$Res>
    implements _$LectureChunkDtoCopyWith<$Res> {
  __$LectureChunkDtoCopyWithImpl(this._self, this._then);

  final _LectureChunkDto _self;
  final $Res Function(_LectureChunkDto) _then;

/// Create a copy of LectureChunkDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? chunkId = null,Object? courseId = null,Object? lectureId = null,Object? text = null,Object? lang = null,Object? slideNo = freezed,Object? topicId = freezed,Object? topicConfidence = freezed,Object? startS = freezed,Object? endS = freezed,}) {
  return _then(_LectureChunkDto(
chunkId: null == chunkId ? _self.chunkId : chunkId // ignore: cast_nullable_to_non_nullable
as String,courseId: null == courseId ? _self.courseId : courseId // ignore: cast_nullable_to_non_nullable
as int,lectureId: null == lectureId ? _self.lectureId : lectureId // ignore: cast_nullable_to_non_nullable
as int,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,lang: null == lang ? _self.lang : lang // ignore: cast_nullable_to_non_nullable
as String,slideNo: freezed == slideNo ? _self.slideNo : slideNo // ignore: cast_nullable_to_non_nullable
as int?,topicId: freezed == topicId ? _self.topicId : topicId // ignore: cast_nullable_to_non_nullable
as int?,topicConfidence: freezed == topicConfidence ? _self.topicConfidence : topicConfidence // ignore: cast_nullable_to_non_nullable
as double?,startS: freezed == startS ? _self.startS : startS // ignore: cast_nullable_to_non_nullable
as double?,endS: freezed == endS ? _self.endS : endS // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}


}

// dart format on
