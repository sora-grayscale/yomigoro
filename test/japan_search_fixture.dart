import 'dart:convert';
import 'package:http/http.dart' as http;

http.Response japan() => http.Response.bytes(
    utf8.encode(jsonEncode({
      'list': [
        for (final isbn in ['9784098501809', '9784098501816'])
          {
            'bibnl-rdf:RDF': {
              'dcndl:BibResource': {
                'dcndl:materialType_rdfs:label-s': '図書',
                'rdfs:seeAlso_rdf:resource-u': [
                  'http://iss.ndl.go.jp/isbn/$isbn'
                ],
                'dc:title': {
                  'rdf:Description': {'rdf:value-s': '葬送のフリーレン'}
                },
                'dcndl:volume': {
                  'rdf:Description': {
                    'rdf:value-s': isbn == '9784098501809' ? 'VOL.1' : 'VOL.2'
                  }
                },
                'dc:creator-s': '山田鐘人 原作',
                'dcterms:extent-s': '177p ; 18cm',
                'dcterms:date-s': '2020.8',
              }
            }
          }
      ]
    })),
    200);
